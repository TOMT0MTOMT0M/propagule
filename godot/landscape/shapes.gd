extends RefCounted
## Fabrique de maillages : touffes, fougères, arbres, lianes, et extraction de surface des champs de distance.


class Builder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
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
		var length := tall * rng.randf_range(0.5, 1.15)
		var lean := rng.randf_range(0.12, 0.75)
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
				b.triangle(previous, previous + 1, tip)
			else:
				var left := b.point(at - side * half, (normal - side * 0.45).normalized(), Vector2(0.0, t), shade)
				b.point(at + side * half, (normal + side * 0.45).normalized(), Vector2(1.0, t), shade)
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
			var half := length * 0.23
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


static func cross_card(width: float, tall: float) -> ArrayMesh:
	var b := Builder.new()
	for k in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP, PI * k / 3.0) * width * 0.5
		var normal := (side.cross(Vector3.UP).normalized() + Vector3.UP * 0.6).normalized()
		_card(b, Vector3.UP * tall * 0.5, side, Vector3.DOWN * tall * 0.5, normal, Color.WHITE)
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


## Arbre ou arbuste : surface 0 écorce, surface 1 rameaux (cartes orientées autour de la couronne).
static func tree(rng: RandomNumberGenerator, tall: float, trunk: float, branches: int, first: float, card: float, bushy: bool) -> ArrayMesh:
	var wood := Builder.new()
	var leaves := Builder.new()
	var stems := rng.randi_range(4, 6) if bushy else 1
	var crown := Vector3.UP * tall * (0.45 if bushy else 0.68)
	for stem in stems:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var at := Vector3.DOWN * 0.3
		var heading := Vector3.UP
		if bushy:
			heading = Vector3(cos(TAU * stem / stems), 1.3, sin(TAU * stem / stems)).normalized()
		var steps := 9
		for i in steps + 1:
			var t := float(i) / steps
			path.append(at)
			radii.append(trunk * (1.0 - t * 0.88) * (1.0 + 0.7 * exp(-t * 14.0)))
			heading = (heading + Vector3(rng.randf_range(-1, 1), 0.35, rng.randf_range(-1, 1)) * 0.16).normalized()
			at += heading * (tall + 0.3) / steps * (0.75 if bushy else 0.95)
		tube(wood, path, radii, 5 if bushy else 10)
		for index in maxi(branches / stems, 1):
			var t := lerpf(first, 0.98, (index + rng.randf()) / maxf(branches / float(stems), 1.0))
			var base := path[int(t * steps)].lerp(path[mini(int(t * steps) + 1, steps)], fposmod(t * steps, 1.0))
			var turn := index * 2.4 + stem + rng.randf_range(-0.4, 0.4)
			var reach := tall * (0.30 if bushy else 0.42) * (1.15 - t * 0.75) * rng.randf_range(0.7, 1.15)
			var way := Vector3(cos(turn), rng.randf_range(0.15, 0.75), sin(turn)).normalized()
			var limb := PackedVector3Array()
			var limb_radii := PackedFloat32Array()
			var tip := base
			for i in 6:
				limb.append(tip)
				limb_radii.append(maxf(trunk * 0.42 * (1.0 - t * 0.6) * (1.0 - i / 5.5), 0.004))
				way = (way + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.9), rng.randf_range(-1, 1)) * 0.24).normalized()
				tip += way * reach / 5.0
			tube(wood, limb, limb_radii, 4 if bushy else 5)
			for i in range(1, 6):
				for _twig in (3 if bushy else 9):
					var spread := Vector3(rng.randfn(), rng.randfn() * 0.7, rng.randfn()) * reach * (0.11 if bushy else 0.12)
					var center := limb[i] + spread
					var outward := (center - crown).normalized()
					var basis := Basis.looking_at((outward + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.5).normalized(), Vector3.UP.rotated(Vector3.FORWARD, 0.3))
					var normal := (outward + Vector3.UP * 0.35).normalized()
					var depth := clampf((center - crown).length() / (tall * 0.42), 0.25, 1.0)
					var size := card * rng.randf_range(0.7, 1.25)
					var roll := basis.rotated(basis.z, rng.randf() * TAU)
					_card(leaves, center, roll.x * size * 0.5, roll.y * size * 0.5, normal, Color(depth, 1.0, 0.0))
	return leaves.commit(wood.commit(ArrayMesh.new()))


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
