extends RefCounted
## Fabrique de maillages : touffes, fougères, arbres, lianes, et extraction de surface des champs de distance.


class Builder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	## Facultatif (un par sommet ou vide) : demi-largeur des brins, pour garder un pixel au loin.
	var sides_ := PackedVector2Array()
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
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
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


static func tube(b: Builder, path: PackedVector3Array, radii: PackedFloat32Array, sides: int) -> void:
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
