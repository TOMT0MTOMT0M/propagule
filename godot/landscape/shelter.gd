extends RefCounted
## Les gîtes propres à un lieu : souche creuse, terrier sous les racines, épave envahie. Chacun
## laisse au centre la place du corps et une entrée vers la rivière (`den.mouth`).

const Shapes := preload("shapes.gd")
const Place := preload("place.gd")


static func build(land: Node3D, den: Node3D) -> void:
	var kit := Kit.new()
	kit.land = land
	kit.den = den
	kit.mouth = Vector3(den.mouth.x, 0.0, den.mouth.y)
	kit.side = Vector3(-kit.mouth.z, 0.0, kit.mouth.x)
	kit.rng.seed = 5100
	match String(Place.get_value("shelter")):
		"stump":
			kit.stump()
		"roots":
			kit.roots()
		"wreck":
			kit.wreck()


class Kit:
	var land: Node3D
	var den: Node3D
	var mouth: Vector3
	var side: Vector3
	var rng := RandomNumberGenerator.new()

	## Hauteur du sol sous un point local, rapportée au plancher du gîte.
	func under(at: Vector3) -> float:
		return (
			land.ground.height(den.position.x + at.x, den.position.z + at.z) - den.position.y
		)

	## Direction au cap `turn` : 0 vers l'entrée.
	func way(turn: float) -> Vector3:
		return mouth * cos(turn) + side * sin(turn)

	func block(at: Vector3, radius: float) -> void:
		land.add_block(den.place + Vector2(at.x, at.z), radius)

	func skin(layer: int, tiles: float, moss: float, tint: Vector3) -> ShaderMaterial:
		var out: ShaderMaterial = land._remains.material(layer, tiles, moss, 0.3, 0.12, 0.9)
		out.set_shader_parameter("tint", tint)
		return out

	func add(mesh: Mesh, material: Material) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		den.add_child(node)
		return node

	## Coque entre deux surfaces (dehors, dedans), trouée là où `open` le dit. `at` rend le point de
	## la peau extérieure pour (u, v) entre 0 et 1.
	func shell(at: Callable, open: Callable, columns: int, rows: int, thick: float) -> ArrayMesh:
		var b := Shapes.Builder.new()
		var points: Array[Vector3] = []
		var normals: Array[Vector3] = []
		var centre := Vector3(0.0, 0.3, 0.0)
		for j in rows + 1:
			for i in columns + 1:
				var u := float(i) / columns
				var v := float(j) / rows
				var here: Vector3 = at.call(u, v)
				var du: Vector3 = at.call(u + 0.004, v) - at.call(u - 0.004, v)
				var dv: Vector3 = at.call(u, v + 0.004) - at.call(u, v - 0.004)
				var n := du.cross(dv).normalized()
				if n.dot(here - centre) < 0.0:
					n = -n
				points.append(here)
				normals.append(n)
		for layer in 2:
			var flip := 1.0 if layer == 0 else -1.0
			for k in points.size():
				var deep := 0.0 if layer == 0 else thick
				var shade := Color(1, 1, 1) if layer == 0 else Color(0.35, 0.35, 0.35)
				b.point(points[k] - normals[k] * deep, normals[k] * flip, Vector2.ZERO, shade)
		var count := points.size()
		var stride := columns + 1
		var holes := {}
		for j in rows:
			for i in columns:
				if open.call((i + 0.5) / columns, (j + 0.5) / rows):
					holes[Vector2i(i, j)] = true
		for j in rows:
			for i in columns:
				if holes.has(Vector2i(i, j)):
					continue
				var a := j * stride + i
				for base: int in [0, count]:
					b.triangle(base + a, base + a + 1, base + a + stride)
					b.triangle(base + a + 1, base + a + stride + 1, base + a + stride)
				# Tranche des bords, pour que la paroi ait une épaisseur.
				var edges := [
					[a, a + 1, Vector2i(i, j - 1)],
					[a + stride, a + stride + 1, Vector2i(i, j + 1)],
					[a, a + stride, Vector2i(i - 1, j)],
					[a + 1, a + stride + 1, Vector2i(i + 1, j)],
				]
				for edge: Array in edges:
					var next: Vector2i = edge[2]
					var around := next.x < 0 or next.x >= columns
					if not holes.has(next) and next.y >= 0 and not around:
						continue
					var p: int = edge[0]
					var q: int = edge[1]
					var out := (points[p] + points[q] - points[a] - points[a + stride + 1]).normalized()
					var first := b.vertices.size()
					for k: int in [p, q, p + count, q + count]:
						b.point(b.vertices[k], out, Vector2.ZERO, Color(0.8, 0.8, 0.8))
					b.triangle(first, first + 1, first + 2)
					b.triangle(first + 1, first + 3, first + 2)
		return b.commit(ArrayMesh.new())

	## Tube noueux le long de quelques points.
	func limb(b: Shapes.Builder, points: Array, from: float, to: float, sides := 9) -> void:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := 6
		for k in points.size() - 1:
			var p0: Vector3 = points[maxi(k - 1, 0)]
			var p1: Vector3 = points[k]
			var p2: Vector3 = points[k + 1]
			var p3: Vector3 = points[mini(k + 2, points.size() - 1)]
			for s in steps:
				var t := float(s) / steps
				var at := p1.cubic_interpolate(p2, p0, p3, t)
				path.append(at + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * from * 0.10)
		path.append(points[-1])
		for k in path.size():
			radii.append(lerpf(from, to, float(k) / (path.size() - 1)) * rng.randf_range(0.85, 1.15))
		Shapes.tube(b, path, radii, sides)

	func stump() -> void:
		var bark := skin(7, 1.1, 0.85, Vector3(0.85, 0.78, 0.68))
		var gap := 0.62
		var at := func(u: float, v: float) -> Vector3:
			var turn := lerpf(gap, TAU - gap, u)
			var flare := 1.0 + 0.45 * pow(1.0 - v, 3.0)
			var ridge := 1.0 + 0.07 * sin(turn * 11.0 + v * 2.0) + 0.05 * sin(turn * 23.0 - v * 5.0)
			var tall := 2.0 + 0.55 * sin(turn * 2.0 + 1.0) + 0.45 * absf(sin(turn * 5.3)) + 0.2 * sin(turn * 17.0)
			var out := way(turn) * 1.85 * flare * ridge
			return out + Vector3.UP * (under(out) - 0.25 + v * (tall + 0.25))
		var never := func(_u: float, _v: float) -> bool: return false
		add(shell(at, never, 72, 12, 0.30), bark)
		var b := Shapes.Builder.new()
		for k in 9:
			var turn := gap + 0.12 + k * (TAU - 2.0 * gap - 0.24) / 8.0
			var out := way(turn)
			var bend := way(turn + rng.randf_range(-0.3, 0.3))
			var far := out * rng.randf_range(3.2, 4.4)
			limb(b, [out * 1.7 + Vector3.UP * 0.7, out * 2.5 + Vector3.UP * (under(out * 2.5) + 0.22), far + Vector3.UP * (under(far) - 0.2)], 0.34, 0.05)
			block(out * 1.95, 0.55)
		# Un pan du tronc tombé en travers fait le toit.
		var back := way(PI)
		limb(b, [back * 2.3 + Vector3.UP * 1.75, back * 0.4 + Vector3.UP * 2.05, mouth * 1.2 + side * 1.4 + Vector3.UP * 1.9, mouth * 2.0 + side * 3.1 + Vector3.UP * (under(mouth * 2.0 + side * 3.1) - 0.1)], 0.52, 0.30, 12)
		limb(b, [side * -1.9 + Vector3.UP * 2.0, back * 0.2 + Vector3.UP * 2.3, side * 1.9 + Vector3.UP * 1.9], 0.30, 0.22)
		b.uvs.resize(b.vertices.size())
		add(b.commit(ArrayMesh.new()), bark)

	func roots() -> void:
		var earth := skin(1, 0.55, 0.9, Vector3(0.85, 0.80, 0.70))
		var bark := skin(7, 1.3, 0.55, Vector3(0.95, 0.82, 0.68))
		var at := func(u: float, v: float) -> Vector3:
			var turn := u * TAU
			var lift := v * 1.45
			var bump := 1.0 + 0.10 * sin(turn * 3.0 + v * 4.0) + 0.06 * sin(turn * 7.0 - v * 9.0)
			var out := way(turn) * 2.35 * bump * cos(minf(lift, 1.5))
			return out + Vector3.UP * (under(out) * (1.0 - v) - 0.2 + 2.1 * sin(minf(lift, 1.45)) * bump)
		var open := func(u: float, v: float) -> bool:
			return absf(angle_difference(u * TAU, 0.0)) < 0.85 * sqrt(maxf(1.0 - pow(v / 0.62, 2.0), 0.0))
		add(shell(at, open, 56, 14, 0.35), earth)
		var b := Shapes.Builder.new()
		# Grosses racines qui enjambent l'entrée, puis d'autres qui courent sur la butte.
		for k in 4:
			var lean := -1.0 if k % 2 == 0 else 1.0
			var start := way(lean * rng.randf_range(0.75, 1.05)) * 2.55
			var finish := way(-lean * rng.randf_range(0.3, 1.0)) * 2.3
			var high := mouth * rng.randf_range(1.5, 2.2) + side * lean * 0.3 + Vector3.UP * rng.randf_range(1.35, 1.8)
			limb(b, [start + Vector3.UP * (under(start) - 0.3), way(lean * 0.8) * 2.35 + Vector3.UP * 1.1, high, finish + Vector3.UP * 0.9], rng.randf_range(0.17, 0.27), 0.08)
		for k in 9:
			var turn := 0.9 + k * (TAU - 1.8) / 8.0
			var far := way(turn + rng.randf_range(-0.3, 0.3)) * rng.randf_range(3.0, 4.2)
			limb(b, [Vector3.UP * 2.2 + way(turn) * 0.4, way(turn) * 1.7 + Vector3.UP * 1.65, way(turn) * 2.45 + Vector3.UP * 0.6, far + Vector3.UP * (under(far) - 0.25)], rng.randf_range(0.16, 0.30), 0.04)
		for k in 7:
			var from := way(rng.randf_range(-0.6, 0.6)) * 2.0 + Vector3.UP * rng.randf_range(1.35, 1.7)
			limb(b, [from, from + Vector3(rng.randfn() * 0.15, -0.45, rng.randfn() * 0.15), from + Vector3(rng.randfn() * 0.2, -rng.randf_range(0.6, 0.9), rng.randfn() * 0.2)], 0.022, 0.004, 4)
		# La souche dont les racines sont nées.
		limb(b, [Vector3.UP * 1.9 - mouth * 0.4, Vector3.UP * 2.9 - mouth * 0.6, Vector3.UP * 3.5 - mouth * 0.9 + side * 0.3], 0.62, 0.38, 14)
		b.uvs.resize(b.vertices.size())
		add(b.commit(ArrayMesh.new()), bark)
		for k in 9:
			var turn := 1.1 + k * (TAU - 2.2) / 8.0
			block(way(turn) * 2.05, 0.55)

	## Une coque de métal retournée : tôles rongées, membrures, proue ouverte vers l'eau.
	func wreck() -> void:
		var rust := skin(5, 0.9, 0.45, Vector3(1.15, 0.50, 0.26))
		var dark := skin(5, 1.4, 0.2, Vector3(0.62, 0.30, 0.18))
		var half := func(v: float) -> float: return 1.95 * sqrt(clampf(v * 2.2 + 0.08, 0.0, 1.0))
		var at := func(u: float, v: float) -> Vector3:
			var turn := (u - 0.5) * PI * 1.06
			var wide: float = half.call(v)
			var along := lerpf(-3.0, 2.0, v)
			var dent := 1.0 + 0.05 * sin(u * 17.0 + v * 9.0) + 0.04 * sin(v * 31.0)
			var out := mouth * along + side * sin(turn) * wide * dent
			var high := pow(maxf(cos(turn), 0.0), 0.7) * wide * 0.98 * dent
			return out + Vector3.UP * (high + under(out) * (1.0 - absf(cos(turn))) - 0.15)
		var open := func(u: float, v: float) -> bool:
			var rot := sin(u * 29.0 + v * 13.0) + sin(u * 11.0 - v * 41.0) + sin(u * 47.0 + v * 23.0)
			return (rot > 2.05 and v > 0.12) or (v > 0.9 and sin(u * 37.0) > 0.2)
		var hull := add(shell(at, open, 44, 26, 0.07), rust)
		var b := Shapes.Builder.new()
		for rib in 8:
			var v := 0.06 + rib * 0.135
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k in 25:
				var u := k / 24.0
				var p: Vector3 = at.call(u, minf(v, 1.0))
				path.append(p * Vector3(1.012, 1.02, 1.012))
				radii.append(0.055)
			Shapes.tube(b, path, radii, 6)
		var keel := PackedVector3Array()
		var keel_radii := PackedFloat32Array()
		for k in 17:
			keel.append(at.call(0.5, k / 16.0) + Vector3.UP * 0.05)
			keel_radii.append(0.10)
		keel.append(keel[-1] + mouth * 0.7 + Vector3.UP * 0.1)
		keel_radii.append(0.03)
		Shapes.tube(b, keel, keel_radii, 7)
		# Une poutre pliée et des tôles tombées devant la proue.
		limb(b, [side * 2.3 + mouth * 1.4 + Vector3.UP * (under(side * 2.3 + mouth * 1.4) - 0.2), side * 2.6 + mouth * 2.4 + Vector3.UP * 0.9, side * 2.0 + mouth * 3.6 + Vector3.UP * (under(side * 2.0 + mouth * 3.6) - 0.1)], 0.08, 0.06, 6)
		b.uvs.resize(b.vertices.size())
		add(b.commit(ArrayMesh.new()), dark)
		for k in 4:
			var sheet := BoxMesh.new()
			sheet.size = Vector3(rng.randf_range(0.6, 1.3), 0.04, rng.randf_range(0.4, 0.9))
			var spot := side * (-1.0 if k % 2 else 1.0) * rng.randf_range(2.3, 3.4) + mouth * rng.randf_range(-2.0, 2.6)
			var node := add(sheet, rust)
			node.position = spot + Vector3.UP * (under(spot) + 0.06)
			node.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		if float(Place.get_value("ivy")) > 0.0:
			land._remains._creepers(hull, hull.mesh, roundi(1100.0 * float(Place.get_value("ivy"))))
		for k in 6:
			var along := -2.7 + k * 0.85
			for way_: float in [-1.0, 1.0]:
				var v := clampf((along + 3.0) / 5.0, 0.0, 1.0)
				block(mouth * along + side * way_ * float(half.call(v)), 0.35)
		block(-mouth * 2.9, 0.5)
