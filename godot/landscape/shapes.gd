extends RefCounted
## Fabrique de maillages : touffes, fougères, arbres, lianes, et extraction de surface des champs de distance.


class Builder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	## Facultatif (un par sommet ou vide) : demi-largeur des brins, pour garder un pixel au loin.
	var sides_ := PackedVector2Array()
	## Facultatif (quatre nombres par sommet ou vide) : ce qu'un shader lit dans `CUSTOM0`.
	var customs := PackedFloat32Array()
	var indices := PackedInt32Array()

	func point(at: Vector3, normal: Vector3, uv: Vector2, color := Color.WHITE) -> int:
		vertices.append(at)
		normals.append(normal)
		uvs.append(uv)
		colors.append(color)
		return vertices.size() - 1

	func triangle(a: int, b: int, c: int) -> void:
		# Godot attend le sens horaire vu de face : on s'aligne sur la normale.
		var face := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])

	func commit(mesh: ArrayMesh) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		if sides_.size() == vertices.size():
			arrays[Mesh.ARRAY_TEX_UV2] = sides_
		arrays[Mesh.ARRAY_INDEX] = indices
		var format := 0
		if not customs.is_empty() and customs.size() == vertices.size() * 4:
			arrays[Mesh.ARRAY_CUSTOM0] = customs
			format = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		return mesh


static func tuft(rng: RandomNumberGenerator, blades: int, segments: int, tall: float, width: float, spread: float) -> ArrayMesh:
	var b := Builder.new()
	for blade in blades:
		var turn := rng.randf() * TAU
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var side := Vector3(-out.z, 0.0, out.x).rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
		var root := Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)) * spread
		var length := tall * ([0.45, 0.75, 1.15][blade % 3] as float) * rng.randf_range(0.85, 1.12)
		var lean := rng.randf_range(0.10, 0.62) if segments > 1 else rng.randf_range(0.2, 0.6)
		var shade := Color(rng.randf(), 0.0, 0.0)
		var at := root
		var previous := -1
		for s in segments + 1:
			var t := float(s) / segments
			var angle := lean * (0.25 + t * 1.5)
			var forward := out * sin(angle) + Vector3.UP * cos(angle)
			var normal := side.cross(forward).normalized()
			var half := width * 0.5 * (1.0 - pow(t, 1.8)) * lerpf(0.75, 1.0, minf(t * 4.0, 1.0))
			if s == segments:
				var tip := b.point(at, normal, Vector2(0.5, t), shade)
				b.sides_.append(Vector2.ZERO)
				b.triangle(previous, previous + 1, tip)
			else:
				var left := b.point(at - side * half, (normal - side * 0.45).normalized(), Vector2(0.0, t), shade)
				b.point(at + side * half, (normal + side * 0.45).normalized(), Vector2(1.0, t), shade)
				b.sides_.append(Vector2(-side.x, -side.z) * half)
				b.sides_.append(Vector2(side.x, side.z) * half)
				if previous >= 0:
					b.triangle(previous, previous + 1, left)
					b.triangle(previous + 1, left + 1, left)
				previous = left
			at += forward * length / segments
	return b.commit(ArrayMesh.new())


## Une touffe de `tuft`, brin pour brin, pour être vue de tout près : dix ou douze segments posés sur la courbe
## qui passe par les points de l'original, et une pointe qui retombe de `arch` (part de la longueur).
## `COLOR.g` vaut 1 : c'est le brin arrondi. De loin il redevient le brin d'origine, triangle pour triangle : chaque
## point glisse sur le rang d'origine qui le précède, les triangles entre deux rangs s'écrasent, le dernier couvre
## tout le segment. Poser le point au milieu du segment droit ne suffit pas : le vent plie l'un en courbe, l'autre non.
## `CUSTOM0` : xyz, du point arrondi à ce rang ; w, la normale du rang (`_pack`). `COLOR.b`, hauteur du rang (v).
## `UV2`, demi-largeur du rang ; `COLOR.a`, celle du brin arrondi sur elle, aux trois quarts. `null` : maillage illisible.
static func rounded(rough: ArrayMesh, arch: float) -> ArrayMesh:
	if rough.get_surface_count() == 0:
		return null
	var from := rough.surface_get_arrays(0)
	if from.size() < Mesh.ARRAY_MAX or from[Mesh.ARRAY_VERTEX] == null:
		return null
	var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = from[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = from[Mesh.ARRAY_COLOR]
	# Un brin : deux points par rang, puis sa pointe, le premier point où v vaut 1.
	var row := 1
	while row <= uvs.size() and uvs[row - 1].y < 0.999:
		row += 1
	if points.is_empty() or row < 3 or points.size() % row != 0:
		return null
	var steps := (row - 1) / 2
	var cuts := 5 if steps < 3 else 4
	var b := Builder.new()
	for blade in points.size() / row:
		var first := blade * row
		var knots := PackedVector3Array()
		for i in steps:
			knots.append((points[first + i * 2] + points[first + i * 2 + 1]) * 0.5)
		knots.append(points[first + row - 1])
		var slopes := PackedVector3Array()
		slopes.resize(steps + 1)
		var length := 0.0
		for i in steps:
			length += knots[i].distance_to(knots[i + 1])
			if i > 0:
				slopes[i] = (knots[i + 1] - knots[i - 1]) * 0.5
		if steps == 1:
			slopes[0] = knots[1] - knots[0]
			slopes[1] = slopes[0]
		else:
			slopes[0] = (knots[1] - knots[0]) * 2.0 - slopes[1]
			slopes[steps] = (knots[steps] - knots[steps - 1]) * 2.0 - slopes[steps - 1]
		var across := points[first + 1] - points[first]
		var width := across.length() / 0.75
		var side := across.normalized()
		var out := knots[steps] - knots[0]
		out = Vector3(out.x, 0.0, out.z).normalized()
		var drop := arch * length * (0.5 + colors[first].r)
		var previous := -1
		var total := steps * cuts
		for s in total + 1:
			var t := float(s) / total
			var k := mini(s / cuts, steps - 1)
			var u := float(s - k * cuts) / cuts
			var at := knots[k] * ((1.0 + 2.0 * u) * (1.0 - u) * (1.0 - u)) + slopes[k] * (u * (1.0 - u) * (1.0 - u))
			at += knots[k + 1] * (u * u * (3.0 - 2.0 * u)) + slopes[k + 1] * (u * u * (u - 1.0))
			at += out * (drop * t * t * t) + Vector3.DOWN * (drop * 0.4 * t * t * t * t)
			var half := width * 0.5 * (1.0 - pow(t, 1.8)) * lerpf(0.75, 1.0, minf(t * 4.0, 1.0))
			var from_half := points[first + k * 2].distance_to(points[first + k * 2 + 1]) * 0.5
			# Une couleur n'a que 256 valeurs, et 1/2 n'en est pas une : la hauteur du rang s'y range en soixantièmes, un
			# nombre entier de 1 à 6 segments (le quart en plus : le moteur coupe ou arrondit, c'est pareil).
			var sixtieths := 60.0 if s == total else roundf(60.0 * k / steps)
			var shade := Color(colors[first].r, 1.0, (sixtieths + 0.25) / 255.0, half / from_half * 0.75)
			var here := b.vertices.size()
			for edge in (1 if s == total else 2):
				var old := first + k * 2 + edge
				var next := first + row - 1 if k == steps - 1 else old + 2
				var spot := at if s == total else at + side * (half * (edge * 2 - 1))
				if s == total:
					old = first + row - 1
				var back := points[old] - spot
				b.point(spot, normals[old].lerp(normals[next], u).normalized(), Vector2(0.5 if s == total else float(edge), t), shade)
				b.sides_.append(Vector2.ZERO if s == total else Vector2(side.x, side.z) * (from_half * (edge * 2 - 1)))
				b.customs.append_array([back.x, back.y, back.z, _pack(normals[old])])
			if s == total:
				b.triangle(previous, previous + 1, here)
			elif previous >= 0:
				b.triangle(previous, previous + 1, here)
				b.triangle(previous + 1, here + 1, here)
			previous = here
	return b.commit(ArrayMesh.new())


## Une normale en un nombre entier, deux fois douze bits : le plus que garde un flottant. `grass.gdshader` la défait.
static func _pack(normal: Vector3) -> float:
	var flat := normal.octahedron_encode() * 4095.0
	return roundf(flat.x) * 4096.0 + roundf(flat.y)


static func fern(rng: RandomNumberGenerator, fronds: int, segments: int) -> ArrayMesh:
	var b := Builder.new()
	for index in fronds:
		var turn := TAU * (index + rng.randf_range(-0.3, 0.3)) / fronds
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var side := Vector3(-out.z, 0.0, out.x)
		var length := rng.randf_range(0.42, 0.72)
		var lift := rng.randf_range(0.15, 0.55)
		var at := out * 0.02
		var previous := -1
		for s in segments + 1:
			var t := float(s) / segments
			var angle := lift + t * t * 1.55
			var forward := out * sin(angle) + Vector3.UP * cos(angle)
			var normal := side.cross(forward).normalized()
			if normal.y < 0.0:
				normal = -normal
			var half := length * 0.15
			# Pliée le long de la nervure : deux pans, pour accrocher la lumière.
			var droop := -normal * half * 0.28
			var tone := Color(0.55 + 0.45 * t, 0.0, 0.0)
			var left := b.point(at - side * half + droop, (normal - side * 0.35).normalized(), Vector2(0.0, 1.0 - t), tone)
			b.point(at, normal, Vector2(0.5, 1.0 - t), tone)
			b.point(at + side * half + droop, (normal + side * 0.35).normalized(), Vector2(1.0, 1.0 - t), tone)
			if previous >= 0:
				for k in 2:
					b.triangle(previous + k, previous + k + 1, left + k)
					b.triangle(previous + k + 1, left + k + 1, left + k)
			previous = left
			at += forward * length / segments
	return b.commit(ArrayMesh.new())


static func ground_leaves(rng: RandomNumberGenerator, cards: int) -> ArrayMesh:
	var b := Builder.new()
	for index in cards:
		var center := Vector3(rng.randf_range(-0.12, 0.12), 0.02 + 0.014 * index, rng.randf_range(-0.12, 0.12))
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
		_card(b, center, basis.x * 0.085, basis.z * 0.085, basis.y, Color(0.6 + 0.4 * index / maxf(cards - 1, 1), 0.0, 0.0))
	return b.commit(ArrayMesh.new())


static func _card(b: Builder, center: Vector3, side: Vector3, down: Vector3, normal: Vector3, color: Color) -> void:
	var a := b.point(center - side - down, normal, Vector2(0, 0), color)
	b.point(center + side - down, normal, Vector2(1, 0), color)
	b.point(center - side + down, normal, Vector2(0, 1), color)
	b.point(center + side + down, normal, Vector2(1, 1), color)
	b.triangle(a, a + 1, a + 2)
	b.triangle(a + 1, a + 3, a + 2)


static func tube(b: Builder, path: PackedVector3Array, radii: PackedFloat32Array, sides: int, capped := false) -> void:
	if capped:
		var last := path.size() - 1
		_cap(b, path, radii, sides, 0, 1)
		_cap(b, path, radii, sides, last, last - 1)
	var previous := -1
	var side := Vector3.RIGHT
	for i in path.size():
		var forward := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - forward * side.dot(forward)).normalized()
		if side.length_squared() < 0.5:
			side = forward.cross(Vector3.FORWARD).normalized()
		var up := forward.cross(side)
		var first := b.vertices.size()
		for k in sides + 1:
			var angle := TAU * k / sides
			var normal := side * cos(angle) + up * sin(angle)
			b.point(path[i] + normal * radii[i], normal, Vector2(float(k) / sides, i), Color.WHITE)
		if previous >= 0:
			for k in sides:
				b.triangle(previous + k, previous + k + 1, first + k)
				b.triangle(previous + k + 1, first + k + 1, first + k)
		previous = first


## Tige noueuse : section cannelée qui tourne, crêtes d'écorce, bourrelets ; `square` l'aplatit
## en barre (métal, bois équarri). La couleur R marque les sillons pour `solid.gdshader`.
static func gnarl(b: Builder, path: PackedVector3Array, radii: PackedFloat32Array, sides: int, noise: FastNoiseLite, rough: float, square := 0.0) -> void:
	var first := b.vertices.size()
	var side := Vector3.RIGHT
	var run := radii[0] * 37.0
	for i in path.size():
		var forward := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - forward * side.dot(forward)).normalized()
		if side.length_squared() < 0.5:
			side = forward.cross(Vector3.FORWARD).normalized()
		var up := forward.cross(side)
		if i > 0:
			run += path[i].distance_to(path[i - 1])
		for k in sides:
			var angle := TAU * k / sides
			var bark := angle + run * 1.3
			var ring := Vector3(cos(bark), sin(bark), 0.0)
			var ridge := 1.0 - absf(noise.get_noise_3d(ring.x * 6.0, ring.y * 6.0, run * 0.7)) * 3.6
			var knot := maxf(noise.get_noise_3d(ring.x * 2.4 + 19.0, ring.y * 2.4, run * 2.6) - 0.12, 0.0) * 1.8
			var grain := noise.get_noise_3d(ring.x * 14.0, ring.y * 14.0, run * 8.0)
			var oval := 0.16 * cos(2.0 * (angle + run * 0.8)) + 0.08 * cos(3.0 * angle - run * 2.1)
			var far := 1.0 + rough * (oval + 0.24 * ridge + 0.32 * knot + 0.10 * grain)
			var flat := pow(pow(absf(cos(angle)), 5.0) + pow(absf(sin(angle)), 5.0), -0.2)
			far *= lerpf(1.0, flat * (0.55 + 0.45 * absf(cos(angle))), square)
			var out := side * cos(angle) + up * sin(angle)
			var cavity := clampf(0.82 + 0.35 * ridge * rough + 0.2 * knot, 0.45, 1.0)
			b.point(path[i] + out * radii[i] * far, out, Vector2.ZERO, Color(cavity, cavity, cavity))
	var from := b.indices.size()
	for i in path.size() - 1:
		for k in sides:
			var a := first + i * sides + k
			var c := first + i * sides + (k + 1) % sides
			b.triangle(a, c, a + sides)
			b.triangle(c, c + sides, a + sides)
	for end: int in [0, path.size() - 1]:
		var next := 1 if end == 0 else end - 1
		var forward := (path[end] - path[next]).normalized()
		var tip := b.point(path[end] + forward * radii[end] * 0.6, forward, Vector2.ZERO)
		for k in sides:
			var a := first + end * sides + k
			var c := first + end * sides + (k + 1) % sides
			b.triangle(tip, a, c)
	# Normales lisses refaites sur le seul morceau qu'on vient d'ajouter.
	var sums := {}
	for t in range(from, b.indices.size(), 3):
		var i := b.indices[t]
		var j := b.indices[t + 1]
		var k := b.indices[t + 2]
		var face := (b.vertices[k] - b.vertices[i]).cross(b.vertices[j] - b.vertices[i])
		for v: int in [i, j, k]:
			sums[v] = sums.get(v, Vector3.ZERO) + face
	for v: int in sums:
		if (sums[v] as Vector3).length_squared() > 0.0:
			b.normals[v] = (sums[v] as Vector3).normalized()


## Bout bombé : un tube coupé net laisse voir son intérieur.
static func _cap(b: Builder, path: PackedVector3Array, radii: PackedFloat32Array, sides: int, at: int, from: int) -> void:
	var forward := (path[at] - path[from]).normalized()
	# Même repère que le tube : on le reconstruit le long du chemin.
	var side := Vector3.RIGHT
	for i in path.size():
		var way := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - way * side.dot(way)).normalized()
		if side.length_squared() < 0.5:
			side = way.cross(Vector3.FORWARD).normalized()
		if i == at:
			break
	var up := (path[mini(at + 1, path.size() - 1)] - path[maxi(at - 1, 0)]).normalized().cross(side)
	var tip := b.point(path[at] + forward * radii[at] * 0.45, forward, Vector2(0.5, at), Color.WHITE)
	for k in sides:
		var first := b.vertices.size()
		for n in 2:
			var angle := TAU * (k + n) / sides
			var out := side * cos(angle) + up * sin(angle)
			b.point(path[at] + out * radii[at], (out + forward).normalized(), Vector2(float(k + n) / sides, at), Color.WHITE)
		b.triangle(tip, first, first + 1)


## Normales lisses refaites d'après les triangles (sens horaire vu de face).
static func _smooth(b: Builder) -> void:
	var sums := PackedVector3Array()
	sums.resize(b.vertices.size())
	for t in range(0, b.indices.size(), 3):
		var i := b.indices[t]
		var j := b.indices[t + 1]
		var k := b.indices[t + 2]
		var face := (b.vertices[k] - b.vertices[i]).cross(b.vertices[j] - b.vertices[i])
		sums[i] += face
		sums[j] += face
		sums[k] += face
	for i in sums.size():
		if sums[i].length_squared() > 0.0:
			b.normals[i] = sums[i].normalized()


static func with_lods(b: Builder) -> ArrayMesh:
	var raw := b.commit(ArrayMesh.new())
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, raw.surface_get_arrays(0))
	importer.generate_lods(60.0, 0.0, [])
	return importer.get_mesh()


## Sphère géodésique unité : `level` subdivisions d'un icosaèdre.
static func _geode(level: int) -> Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var points: Array[Vector3] = []
	for v: Vector3 in [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]:
		points.append(v.normalized())
	var faces := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	])
	for _pass in level:
		var middle := {}
		var next := PackedInt32Array()
		for f in range(0, faces.size(), 3):
			var mids := PackedInt32Array()
			for e in 3:
				var a := faces[f + e]
				var c := faces[f + (e + 1) % 3]
				var key := Vector2i(mini(a, c), maxi(a, c))
				if not middle.has(key):
					middle[key] = points.size()
					points.append((points[a] + points[c]).normalized())
				mids.append(middle[key])
			next.append_array([faces[f], mids[0], mids[2], faces[f + 1], mids[1], mids[0], faces[f + 2], mids[2], mids[1], mids[0], mids[1], mids[2]])
		faces = next
	return [points, faces]


static func _softmin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## Bloc arrondi aux cassures émoussées : `cuts` plans rabotent une sphère bosselée, la base
## est plate et un peu élargie. Rayon à peu près 1. `level` 4 : 5 120 triangles, 3 : 1 280.
static func boulder(seed_value: int, rough: float, cuts: int, level := 4, lods := true, soft := 0.14) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.5
	noise.fractal_octaves = 3
	var planes: Array[Vector4] = []
	for k in cuts:
		var n := Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()).normalized()
		planes.append(Vector4(n.x, n.y, n.z, rng.randf_range(0.68, 0.98)))
	var geode := _geode(level)
	var dirs: Array[Vector3] = geode[0]
	var faces: PackedInt32Array = geode[1]
	var b := Builder.new()
	for dir in dirs:
		var bump := noise.get_noise_3dv(dir * 1.3) * 2.0 + noise.get_noise_3dv(dir * 4.0 + Vector3.ONE * 9.0) * 0.5
		var far := 1.0 + rough * bump
		for plane in planes:
			var toward := dir.dot(Vector3(plane.x, plane.y, plane.z))
			if toward > 0.2:
				far = _softmin(far, plane.w / toward, soft)
		if dir.y < -0.3:
			far = _softmin(far, 0.55 / -dir.y, 0.18)
		var at := dir * far
		var flare := 1.0 + 0.12 * smoothstep(0.1, -0.6, dir.y)
		at.x *= flare
		at.z *= flare
		var cavity := clampf(0.92 + noise.get_noise_3dv(dir * 4.0) * 0.5, 0.6, 1.0)
		b.point(at, dir, Vector2.ZERO, Color(cavity, cavity, cavity))
	for f in range(0, faces.size(), 3):
		b.triangle(faces[f], faces[f + 1], faces[f + 2])
	_smooth(b)
	return with_lods(b) if lods else b.commit(ArrayMesh.new())


## Plaque échouée ou glaçon : contour irrégulier sans pointes, tranche franche, dessus bombé.
## Rayon 1, épaisseur `tall`.
static func floe(seed_value: int, tall: float) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.8
	noise.fractal_octaves = 3
	var sides := 32
	var b := Builder.new()
	var rings := [[0.0, 1.0], [0.55, 0.95], [0.9, 0.8], [1.0, 0.5], [0.97, -0.6]]
	for r in rings.size():
		for i in sides:
			var a := TAU * i / sides
			var dir := Vector2.from_angle(a)
			var far: float = 1.0 + noise.get_noise_2dv(dir * 1.2) * 0.32 + noise.get_noise_2dv(dir * 3.5) * 0.07
			var at := dir * far * float(rings[r][0])
			var up: float = tall * float(rings[r][1]) * (1.0 + noise.get_noise_2dv(at * 2.0) * 0.2)
			var out := Vector3(dir.x, 0.0, dir.y) * smoothstep(0.6, 1.0, float(rings[r][0]))
			b.point(Vector3(at.x, up, at.y), (Vector3.UP + out * 1.5).normalized(), Vector2.ZERO)
	for r in rings.size() - 1:
		for i in sides:
			var a := r * sides + i
			var c := r * sides + (i + 1) % sides
			b.triangle(a, c, a + sides)
			b.triangle(c, c + sides, a + sides)
	_smooth(b)
	return b.commit(ArrayMesh.new())


## Ne garde que le plus gros morceau : les éclats détachés d'un champ flotteraient.
static func keep_main(b: Builder) -> void:
	var root := PackedInt32Array()
	root.resize(b.vertices.size())
	for i in root.size():
		root[i] = i
	for t in range(0, b.indices.size(), 3):
		for e in 2:
			var x := b.indices[t]
			var y := b.indices[t + e + 1]
			while root[x] != x:
				root[x] = root[root[x]]
				x = root[x]
			while root[y] != y:
				root[y] = root[root[y]]
				y = root[y]
			root[y] = x
	var count := {}
	var best := -1
	var most := 0
	for i in root.size():
		var x := i
		while root[x] != x:
			x = root[x]
		root[i] = x
		var held: int = count.get(x, 0)
		count[x] = held + 1
		if held + 1 > most:
			best = x
			most = held + 1
	var keep := PackedInt32Array()
	for t in range(0, b.indices.size(), 3):
		if root[b.indices[t]] == best:
			keep.append_array([b.indices[t], b.indices[t + 1], b.indices[t + 2]])
	b.indices = keep
	compact(b)


## Retire les sommets qu'aucun triangle n'emploie.
static func compact(b: Builder) -> void:
	var remap := PackedInt32Array()
	remap.resize(b.vertices.size())
	remap.fill(-1)
	var out := Builder.new()
	for k in b.indices.size():
		var i := b.indices[k]
		if remap[i] < 0:
			remap[i] = out.point(b.vertices[i], b.normals[i], b.uvs[i], b.colors[i])
		b.indices[k] = remap[i]
	b.vertices = out.vertices
	b.normals = out.normals
	b.uvs = out.uvs
	b.colors = out.colors


## Rameau : base sur la branche, plié le long de l'axe, pointe qui retombe. `fine` : 8 triangles, sinon 2.
static func _sprig(b: Builder, base: Vector3, way: Vector3, up: Vector3, size: float, normal: Vector3, color: Color, fine: bool) -> void:
	var side := way.cross(up).normalized()
	var face := side.cross(way).normalized()
	var rows := 2 if fine else 1
	var columns := 2 if fine else 1
	var first := b.vertices.size()
	for j in rows + 1:
		var t := float(j) / rows
		for i in columns + 1:
			var u := float(i) / columns
			var fold := absf(u - 0.5) * 2.0
			var at := base + way * size * t * (1.0 - 0.06 * t) + side * size * (u - 0.5) - face * size * (0.17 * fold + 0.16 * t * t)
			var shade := (normal + side * (u - 0.5) * 0.7 + way * (t - 0.4) * 0.4).normalized()
			b.point(at, shade, Vector2(u, 1.0 - t), Color(color.r, color.g * (0.35 + 0.65 * t), color.b, color.a))
	for j in rows:
		for i in columns:
			var a := first + j * (columns + 1) + i
			b.triangle(a, a + 1, a + columns + 1)
			b.triangle(a + 1, a + columns + 2, a + columns + 1)


## Silhouette de la couronne : portée des branches selon la hauteur (0 à 1).
static func _profile(habit: String, t: float, first: float) -> float:
	var u := clampf((t - first) / (1.0 - first), 0.0, 1.0)
	if habit == "pine":
		return (1.05 - u) * 0.27
	if habit == "airy":
		return 0.40 * pow(maxf(1.0 - pow(absf(u - 0.62) / 0.75, 2.0), 0.02), 0.6)
	if habit == "bush":
		return 0.42 * (1.1 - 0.7 * u)
	if habit == "umbrella":
		return 0.62 * pow(maxf(1.0 - pow(absf(u - 0.55) / 0.62, 2.0), 0.05), 0.4)
	if habit == "column":
		return 0.17 * pow(maxf(1.0 - pow(absf(u - 0.4) / 0.66, 2.0), 0.04), 0.5)
	if habit == "weeping":
		return 0.52 * pow(maxf(1.0 - pow(absf(u - 0.5) / 0.7, 2.0), 0.05), 0.5)
	return 0.50 * pow(maxf(1.0 - pow(absf(u - 0.38) / 0.78, 2.0), 0.03), 0.55)


## Arbre ou arbuste : surface 0 écorce, surface 1 rameaux. Même graine = même arbre à chaque niveau de détail.
## Rang 0 : tronc, charpentières, ramilles et rameaux pliés ; rang 1 : le tiers des rameaux, agrandis.
static func tree(seed_value: int, spec: Dictionary, rank: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := Builder.new()
	var leaves := Builder.new()
	var habit: String = spec.habit
	var tall: float = spec.tall
	var trunk: float = spec.trunk
	var first: float = spec.first
	var bushy := habit == "bush"
	var stems := 6 if bushy else 1
	var steps := 10
	var crown := Vector3(rng.randf_range(-0.05, 0.05) * tall, tall * (0.5 if bushy else lerpf(first, 1.0, 0.48)), rng.randf_range(-0.05, 0.05) * tall)
	var girth := Vector3(tall * 0.42, tall * (1.0 - first) * 0.55, tall * 0.42)
	var count := 0
	var lost := rng.randf() * TAU
	for stem in stems:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var at := Vector3.DOWN * 0.3
		var heading := Vector3.UP
		if bushy:
			heading = Vector3(cos(TAU * stem / stems) * 0.7, 1.0, sin(TAU * stem / stems) * 0.7).normalized()
			at = Vector3(heading.x, -0.05, heading.z) * 0.06
		var wander := 0.05 if habit == "pine" else 0.17
		for i in steps + 1:
			var t := float(i) / steps
			path.append(at)
			radii.append(trunk * (1.0 - t * 0.9) * (1.0 + 0.9 * exp(-t * 16.0)))
			heading = (heading + Vector3(rng.randf_range(-1, 1), 0.45, rng.randf_range(-1, 1)) * wander).normalized()
			at += heading * (tall + 0.3) / steps * (0.72 if bushy else 0.97)
		tube(wood, path, radii, [4 if bushy else 12, 3 if bushy else 6][rank])
		if not bushy:
			_root_flare(wood, seed_value, trunk, rank)
		var limbs: int = maxi(spec.branches / stems, 1)
		for index in limbs:
			var t := clampf(lerpf(first, 0.99, pow((index + rng.randf() * 0.7) / limbs, 0.9)), 0.0, 0.999)
			var low := int(t * steps)
			var base := path[low].lerp(path[low + 1], t * steps - low)
			var turn := index * 2.399 + stem + rng.randf_range(-0.5, 0.5)
			var reach := tall * _profile(habit, t, first) * rng.randf_range(0.55, 1.12)
			# Un côté plus maigre que l'autre et quelques trouées : la silhouette n'est plus une boule.
			reach *= 1.0 - 0.38 * maxf(cos(turn - lost), 0.0) * (0.0 if habit == "pine" else 1.0)
			var rise := rng.randf_range(-0.05, 0.12) if habit == "pine" else lerpf(rng.randf_range(0.25, 0.6), 1.3, t * t)
			if habit == "umbrella":
				rise = rng.randf_range(0.15, 0.45)
			elif habit == "column":
				rise = rng.randf_range(1.6, 2.6)
			elif habit == "weeping":
				rise = rng.randf_range(0.5, 1.0)
			var way := Vector3(cos(turn), rise, sin(turn)).normalized()
			var limb := PackedVector3Array()
			var limb_radii := PackedFloat32Array()
			var tip := base
			var thick := maxf(trunk * 0.40 * (1.0 - t * 0.7) * clampf(reach / (tall * 0.3), 0.3, 1.0), 0.006)
			for i in 7:
				limb.append(tip)
				limb_radii.append(maxf(thick * (1.0 - i / 6.4), 0.003))
				var pull := -0.02 if habit == "pine" else 0.16
				if habit == "umbrella":
					pull = 0.03
				elif habit == "weeping":
					pull = -0.34
				way = (way + Vector3(rng.randf_range(-1, 1) * 0.26, pull + rng.randf_range(-0.2, 0.2), rng.randf_range(-1, 1) * 0.26)).normalized()
				tip += way * reach / 6.0
			tube(wood, limb, limb_radii, [4 if bushy else 6, 3][rank])
			var clump := limb[4]
			for i in range(1 if habit == "pine" else 2, 7):
				for twig in (1 if bushy else 2):
					var p := limb[i]
					var along := (limb[i] - limb[i - 1]).normalized()
					var fan := along.cross(Vector3.UP).normalized() * (1.0 if (i + twig) % 2 else -1.0)
					var branch := (along * 0.7 + fan * rng.randf_range(0.4, 1.1) + Vector3.UP * rng.randf_range(-0.25, 0.55)).normalized()
					if i == 6 and twig == 0:
						branch = along
					var span := reach * rng.randf_range(0.16, 0.36) * (0.6 if habit == "pine" else 1.0)
					var end := p + branch * span
					if rank == 0:
						tube(wood, PackedVector3Array([p, p + branch * span * 0.5, end + Vector3.DOWN * span * 0.06]), PackedFloat32Array([thick * 0.28, thick * 0.18, 0.002]), 3)
					var phase := rng.randf()
					for k in 0 if spec.get("bare", false) else int(spec.sprigs):
						var u := (k + 1.0) / float(spec.sprigs)
						var center := p + branch * span * u
						var scatter := Vector3(rng.randfn(), rng.randfn() * 0.7, rng.randfn()) * 0.42
						var lay := (branch + scatter + Vector3.UP * (0.02 if habit == "pine" else (-1.3 if habit == "weeping" else 0.18))).normalized()
						var out := ((center - crown) / girth)
						var depth := clampf(out.length() * 0.95 - 0.05, 0.0, 1.0)
						var normal := (out.normalized() * 0.65 + (center - clump).normalized() * 0.45 + Vector3.UP * 0.22).normalized()
						var size: float = spec.card * rng.randf_range(0.65, 1.2)
						var tilt := (Vector3.UP + Vector3(rng.randfn(), rng.randfn() * 0.4, rng.randfn()) * 0.55).normalized()
						var tone := Color(depth, clampf(0.3 + 0.7 * u, 0.0, 1.0), rng.randf(), phase)
						count += 1
						if rank == 0:
							_sprig(leaves, center, lay, tilt, size, normal, tone, true)
						elif count % 3 == 0:
							_sprig(leaves, center - lay * size * 0.2, lay, tilt, size * 1.6, normal, tone, false)
	if leaves.vertices.is_empty():
		# Arbre mort : une surface vide n'existe pas, on en laisse une réduite à un point.
		for k in 3:
			leaves.point(Vector3.UP * tall * 0.5, Vector3.UP, Vector2.ZERO)
		leaves.triangle(0, 1, 2)
	return leaves.commit(wood.commit(ArrayMesh.new()))


## Départs de racines : le pied s'évase et plonge en terre au lieu d'en sortir en cylindre.
## Tirage à part : la ramure de l'arbre ne change pas. Le pied est assombri (contact).
static func _root_flare(wood: Builder, seed_value: int, trunk: float, rank: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 977
	var count := 6
	var start := rng.randf() * TAU
	var bark_noise := FastNoiseLite.new()
	bark_noise.seed = seed_value
	bark_noise.frequency = 1.0
	for i in count:
		var turn := start + TAU * i / count + rng.randf_range(-0.35, 0.35)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var side := Vector3(-out.z, 0.0, out.x) * rng.randf_range(-0.9, 0.9)
		var reach := trunk * rng.randf_range(3.5, 7.0)
		var thick := trunk * rng.randf_range(0.3, 0.5)
		var path := PackedVector3Array([
			out * trunk * 0.2 + Vector3.UP * trunk * rng.randf_range(1.3, 1.9),
			out * trunk * 1.35 + side * trunk * 0.2 + Vector3.UP * trunk * 0.22,
			out * reach * 0.5 + side * trunk * 0.9 + Vector3.DOWN * 0.06,
			out * reach * 0.75 + side * trunk + Vector3.DOWN * 0.3,
			out * reach * 0.9 + side * trunk * 1.5 + Vector3.DOWN * 0.85,
		])
		var radii := PackedFloat32Array([thick * 0.35, thick, thick * 0.55, thick * 0.32, 0.015])
		if rank > 0:
			tube(wood, path, radii, 3)
			continue
		# Courbe lissée et écorce : sans elles la racine fait un coude à facettes.
		var curve := PackedVector3Array()
		var girths := PackedFloat32Array()
		for k in 17:
			var at := k / 4.0
			var j := mini(int(at), 3)
			var u := at - j
			curve.append(path[j].cubic_interpolate(path[j + 1], path[maxi(j - 1, 0)], path[mini(j + 2, 4)], u))
			girths.append(lerpf(radii[j], radii[j + 1], u))
		gnarl(wood, curve, girths, 10, bark_noise, 0.45)
	for i in wood.vertices.size():
		var shade := lerpf(0.3, 1.0, smoothstep(0.0, trunk * 2.6, wood.vertices[i].y))
		wood.colors[i] = Color(shade, wood.colors[i].g, wood.colors[i].b)


## Sphère écrasée à bas prix (baies, chapeaux, corps d'insecte) ; couleur = teinte par sommet.
static func ball(b: Builder, center: Vector3, basis: Basis, color: Color, rings := 5, sides := 8, top_only := false) -> void:
	var first := b.vertices.size()
	for j in rings + 1:
		var lat := PI * j / rings * (0.55 if top_only else 1.0)
		for i in sides + 1:
			var lon := TAU * i / sides
			var n := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
			b.point(center + basis * n, (basis.inverse().transposed() * n).normalized(), Vector2(float(i) / sides, float(j) / rings), color)
	for j in rings:
		for i in sides:
			var a := first + j * (sides + 1) + i
			b.triangle(a, a + 1, a + sides + 1)
			b.triangle(a + 1, a + sides + 2, a + sides + 1)


## Surface nets : un sommet par cellule traversée, normale et cavité lues dans le champ.
static func surface(field: PackedFloat32Array, dims: Vector3i, cell: Vector3) -> Array:
	var b := Builder.new()
	var nx := dims.x
	var nxy := dims.x * dims.y
	var index_of := PackedInt32Array()
	index_of.resize(field.size())
	index_of.fill(-1)
	var corners := PackedInt32Array([0, 1, nx, nx + 1, nxy, nxy + 1, nxy + nx, nxy + nx + 1])
	var limit := cell.length() * 1.6
	var center := Vector3(dims - Vector3i.ONE) * 0.5
	for z in dims.z - 1:
		for y in dims.y - 1:
			var row := z * nxy + y * nx
			for x in dims.x - 1:
				var at := row + x
				if absf(field[at]) > limit:
					continue
				var inside := 0
				for k in 8:
					if field[at + corners[k]] < 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var hits := 0
				for k in 8:
					var va := field[at + corners[k]]
					for axis in 3:
						if (k >> axis) & 1:
							continue
						var vb := field[at + corners[k | (1 << axis)]]
						if (va < 0.0) != (vb < 0.0):
							var p := Vector3(k & 1, (k >> 1) & 1, k >> 2)
							p[axis] += va / (va - vb)
							sum += p
							hits += 1
				var q := Vector3(x, y, z) + sum / hits
				var normal := Vector3(
					_read(field, dims, q + Vector3.RIGHT) - _read(field, dims, q + Vector3.LEFT),
					_read(field, dims, q + Vector3.UP) - _read(field, dims, q + Vector3.DOWN),
					_read(field, dims, q + Vector3.BACK) - _read(field, dims, q + Vector3.FORWARD)
				) / cell
				normal = normal.normalized()
				var probe := _read(field, dims, q + normal * 0.09 / cell) / 0.09
				index_of[at] = b.point((q - center) * cell, normal, Vector2.ZERO, Color(clampf(probe * 1.1, 0.0, 1.0), 0, 0))
	var steps := PackedInt32Array([1, nx, nxy])
	for z in range(1, dims.z - 1):
		for y in range(1, dims.y - 1):
			var row := z * nxy + y * nx
			for x in range(1, dims.x - 1):
				var at := row + x
				if index_of[at] < 0:
					continue
				var low := field[at] < 0.0
				for axis in 3:
					if low == (field[at + steps[axis]] < 0.0):
						continue
					var u := steps[(axis + 1) % 3]
					var v := steps[(axis + 2) % 3]
					var a := index_of[at]
					var c := index_of[at - u]
					var d := index_of[at - u - v]
					var e := index_of[at - v]
					if c < 0 or d < 0 or e < 0:
						continue
					b.triangle(a, c, d)
					b.triangle(a, d, e)
	keep_main(b)
	return [b]


static func _read(field: PackedFloat32Array, dims: Vector3i, q: Vector3) -> float:
	var x := clampf(q.x, 0.0, dims.x - 1.001)
	var y := clampf(q.y, 0.0, dims.y - 1.001)
	var z := clampf(q.z, 0.0, dims.z - 1.001)
	var i := int(x)
	var j := int(y)
	var k := int(z)
	var at := (k * dims.y + j) * dims.x + i
	x -= i
	y -= j
	z -= k
	var up := dims.x
	var deep := dims.x * dims.y
	return lerpf(
		lerpf(lerpf(field[at], field[at + 1], x), lerpf(field[at + up], field[at + up + 1], x), y),
		lerpf(lerpf(field[at + deep], field[at + deep + 1], x), lerpf(field[at + deep + up], field[at + deep + up + 1], x), y),
		z
	)
