extends RefCounted
## Les gîtes propres à un lieu. Chacun laisse au centre la place du corps et une entrée vers la
## rivière (`den.mouth`) : souche creuse, tronc couché, racines, grotte de glace ou de sel, galerie de
## mine, orgues de basalte, coque échouée, citerne crevée, dalles effondrées.

const Shapes := preload("shapes.gd")
const Place := preload("place.gd")
const Matter := preload("matter.gd")


static func build(land: Node3D, den: Node3D) -> void:
	var kit := Kit.new()
	kit.land = land
	kit.den = den
	kit.mouth = Vector3(den.mouth.x, 0.0, den.mouth.y)
	kit.side = Vector3(-kit.mouth.z, 0.0, kit.mouth.x)
	kit.rng.seed = 5100
	kit.noise.seed = 5101
	kit.noise.frequency = 0.38
	kit.noise.fractal_octaves = 3
	kit.call(String(Place.get_value("shelter")))


class Kit:
	var land: Node3D
	var den: Node3D
	var mouth: Vector3
	var side: Vector3
	var rng := RandomNumberGenerator.new()
	var noise := FastNoiseLite.new()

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

	func add(mesh: Mesh, material: Material, at := Vector3.ZERO, basis := Basis.IDENTITY) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.transform = Transform3D(basis, at)
		den.add_child(node)
		return node

	## Posé sur le sol, enfoncé d'une part `sink` de sa taille.
	func stone(mesh: Mesh, material: Material, at: Vector3, size: Vector3, sink := 0.3, lean := 0.35) -> MeshInstance3D:
		var basis := Basis.from_euler(Vector3(rng.randfn() * lean, rng.randf() * TAU, rng.randfn() * lean))
		at.y = under(at) + size.y * (1.0 - sink * 2.0)
		return add(mesh, material, at, basis.scaled_local(size))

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
				var tone := 1.0 if layer == 0 else 0.4
				b.point(points[k] - normals[k] * deep, normals[k] * flip, Vector2.ZERO, Color(tone, tone, tone))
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
						b.point(b.vertices[k], out, Vector2.ZERO, Color(0.7, 0.7, 0.7))
					b.triangle(first, first + 1, first + 2)
					b.triangle(first + 1, first + 3, first + 2)
		return b.commit(ArrayMesh.new())

	## Tube noueux le long de quelques points.
	func limb(b: Shapes.Builder, points: Array, from: float, to: float, sides := 16) -> void:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := 10
		for k in points.size() - 1:
			var p0: Vector3 = points[maxi(k - 1, 0)]
			var p1: Vector3 = points[k]
			var p2: Vector3 = points[k + 1]
			var p3: Vector3 = points[mini(k + 2, points.size() - 1)]
			for s in steps:
				var t := float(s) / steps
				var at := p1.cubic_interpolate(p2, p0, p3, t)
				path.append(at + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * from * 0.06)
		path.append(points[-1])
		for k in path.size():
			var knot := 1.0 + 0.22 * noise.get_noise_1d(k * 0.23 + from * 40.0)
			radii.append(lerpf(from, to, float(k) / (path.size() - 1)) * knot * rng.randf_range(0.94, 1.06))
		Shapes.tube(b, path, radii, sides)

	func wood(b: Shapes.Builder, material: Material) -> void:
		b.uvs.resize(b.vertices.size())
		add(b.commit(ArrayMesh.new()), material)

	## Chapeaux en console, en étage sur l'écorce.
	func brackets(at: Vector3, out: Vector3, count: int, color: Color) -> void:
		var flesh := Matter.mineral(color, color.darkened(0.55), 0.7, 3.0, 0.5)
		var disc := Matter.lump(71, 0.18)
		for k in count:
			var spot := at + Vector3(rng.randfn() * 0.12, k * 0.14, rng.randfn() * 0.12)
			var wide := rng.randf_range(0.10, 0.22)
			add(disc, flesh, spot, Basis.looking_at(out).scaled_local(Vector3(wide, wide * 0.22, wide * 0.75)))

	## Une souche énorme, évidée : écorce en côtes profondes, couronne d'échardes, contreforts.
	func stump() -> void:
		var bark := skin(7, 1.5, 0.9, Vector3(0.95, 0.82, 0.68))
		var gap := 0.60
		var at := func(u: float, v: float) -> Vector3:
			var lip := gap * (1.0 - 0.35 * v) + 0.12 * noise.get_noise_2d(v * 7.0, 41.0)
			var turn := lerpf(lip, TAU - lip, u)
			var flare := 1.0 + 0.55 * pow(1.0 - v, 3.0) * (1.0 + 0.6 * maxf(sin(turn * 5.0), 0.0))
			var furrow := noise.get_noise_3d(cos(turn) * 9.0, v * 1.2, sin(turn) * 9.0)
			var ridge := 1.0 + 0.20 * furrow + 0.05 * noise.get_noise_3d(cos(turn) * 24.0, v * 5.0, sin(turn) * 24.0)
			var ragged := noise.get_noise_2d(turn * 2.2, 3.0) * 1.1 + noise.get_noise_2d(turn * 11.0, 9.0) * 0.28
			var tall := 2.0 + ragged + 0.5 * pow(maxf(sin(turn * 1.0 + 3.0), 0.0), 2.0)
			var out := way(turn) * 1.9 * flare * ridge
			return out + Vector3.UP * (under(out) - 0.25 + v * (tall + 0.25))
		var never := func(_u: float, _v: float) -> bool: return false
		add(shell(at, never, 150, 26, 0.34), bark)
		var b := Shapes.Builder.new()
		for k in 7:
			var turn := gap + 0.15 + k * (TAU - 2.0 * gap - 0.3) / 6.0
			var out := way(turn)
			var bend := way(turn + rng.randf_range(-0.35, 0.35))
			var far := bend * rng.randf_range(3.3, 4.6)
			limb(b, [out * 1.8 + Vector3.UP * 0.8, out * 2.5 + Vector3.UP * (under(out * 2.5) + 0.20), far + Vector3.UP * (under(far) - 0.22)], 0.36, 0.05)
			block(out * 2.0, 0.55)
		# Le tronc cassé est tombé en travers de la souche : il fait le toit.
		var back := way(PI)
		limb(b, [back * 2.6 + Vector3.UP * 2.0, Vector3.UP * 2.35, mouth * 1.1 + side * 1.6 + Vector3.UP * 2.0, mouth * 2.2 + side * 3.4 + Vector3.UP * (under(mouth * 2.2 + side * 3.4) + 0.1)], 0.60, 0.34, 24)
		limb(b, [side * -2.0 + Vector3.UP * 1.9, back * 0.3 + Vector3.UP * 2.6, side * 2.0 + Vector3.UP * 1.8], 0.34, 0.24)
		wood(b, bark)
		brackets(way(1.2) * 2.2 + Vector3.UP * 0.6, way(1.2), 4, Color(0.62, 0.42, 0.20))
		brackets(way(-1.5) * 2.15 + Vector3.UP * 0.9, way(-1.5), 3, Color(0.70, 0.55, 0.32))

	## Un tronc géant couché et creux, dont le bout ouvert fait l'entrée.
	func log() -> void:
		var bark := skin(7, 1.2, 1.0, Vector3(1.10, 0.88, 0.68))
		var heart := skin(7, 2.4, 0.15, Vector3(2.3, 1.55, 0.95))
		var thick := 0.42
		var radius := func(turn: float, along: float) -> float:
			var furrow := noise.get_noise_3d(cos(turn) * 14.0, along * 0.35, sin(turn) * 14.0)
			var swell := noise.get_noise_3d(cos(turn) * 3.0, along * 0.9, sin(turn) * 3.0)
			return (1.72 + 0.14 * maxf(-along - 1.0, 0.0) / 2.6) * (1.0 + 0.14 * furrow + 0.10 * swell)
		var end := func(turn: float, front: bool) -> float:
			var torn := noise.get_noise_2d(turn * 2.5, 7.0 if front else 31.0) * 0.8 + noise.get_noise_2d(turn * 11.0, 3.0) * 0.35
			return (1.7 if front else -3.5) + torn
		var spot := func(turn: float, along: float, r: float) -> Vector3:
			return mouth * along + side * sin(turn) * r + Vector3.UP * (cos(turn) * r * 0.90 + 1.15)
		var at := func(u: float, v: float) -> Vector3:
			var turn := u * TAU
			var along := lerpf(end.call(turn, false), end.call(turn, true), v)
			return spot.call(turn, along, radius.call(turn, along))
		var never := func(_u: float, _v: float) -> bool: return false
		add(shell(at, never, 128, 40, thick), bark)
		# La tranche du bois aux deux bouts, en anneau clair et fendu.
		for front: bool in [true, false]:
			var ring := Shapes.Builder.new()
			var facing := mouth if front else -mouth
			for i in 129:
				var turn := i / 128.0 * TAU
				var along: float = end.call(turn, front)
				var outer: float = radius.call(turn, along)
				for k in 4:
					var r := outer - thick * k / 3.0
					var jag := noise.get_noise_2d(turn * 9.0, k * 2.0) * 0.16 * (1.0 if k == 1 or k == 2 else 0.0)
					ring.point(spot.call(turn, along + jag, r), facing, Vector2.ZERO, Color.WHITE)
			for i in 128:
				for k in 3:
					var p := i * 4 + k
					ring.triangle(p, p + 1, p + 4)
					ring.triangle(p + 1, p + 5, p + 4)
			add(ring.commit(ArrayMesh.new()), heart)
		var b := Shapes.Builder.new()
		for k in 6:
			var turn := (-1.0 if k % 2 else 1.0) * rng.randf_range(0.5, 1.5)
			var from := -mouth * rng.randf_range(0.4, 3.0) + side * sin(turn) * 1.7 + Vector3.UP * (cos(turn) * 1.6 + 1.1)
			var far := from + side * signf(turn) * rng.randf_range(1.0, 2.2)
			far.y = under(far) - 0.2
			limb(b, [from, (from + far) * 0.5 + side * signf(turn) * 0.5 + Vector3.UP * 0.3, far], 0.17, 0.03)
		limb(b, [-mouth * 3.4 + Vector3.UP * 1.3, -mouth * 4.6 + Vector3.UP * 0.9 + side * 0.6, -mouth * 5.6 + Vector3.UP * (under(-mouth * 5.6) - 0.2) + side], 0.75, 0.3, 24)
		wood(b, bark)
		brackets(side * 1.85 + mouth * 0.6 + Vector3.UP * 0.6, side, 5, Color(0.66, 0.30, 0.10))
		brackets(-side * 1.85 - mouth * 1.4 + Vector3.UP * 0.9, -side, 4, Color(0.72, 0.58, 0.36))
		for k in 7:
			var along := -3.2 + k * 0.75
			for s: float in [-1.0, 1.0]:
				block(mouth * along + side * s * 1.75, 0.4)
		block(-mouth * 3.6, 1.0)

	func roots() -> void:
		var earth := skin(1, 0.55, 0.9, Vector3(0.85, 0.80, 0.70))
		var bark := skin(7, 1.6, 0.6, Vector3(0.95, 0.82, 0.68))
		var at := func(u: float, v: float) -> Vector3:
			var gap := 0.85 * sqrt(maxf(1.0 - pow(v / 0.62, 2.0), 0.0))
			var turn := lerpf(gap, TAU - gap, u)
			var lift := v * 1.45
			var bump := 1.0 + 0.30 * noise.get_noise_3d(cos(turn) * 2.0, v * 2.0, sin(turn) * 2.0) + 0.08 * noise.get_noise_3d(cos(turn) * 8.0, v * 8.0, sin(turn) * 8.0)
			var out := way(turn) * 2.35 * bump * cos(minf(lift, 1.5))
			return out + Vector3.UP * (under(out) * (1.0 - v) - 0.2 + 2.1 * sin(minf(lift, 1.45)) * bump)
		var never := func(_u: float, _v: float) -> bool: return false
		add(shell(at, never, 96, 36, 0.35), earth)
		var b := Shapes.Builder.new()
		# Grosses racines qui enjambent l'entrée, puis d'autres qui courent sur la butte.
		for k in 5:
			var lean := -1.0 if k % 2 == 0 else 1.0
			var start := way(lean * rng.randf_range(0.75, 1.05)) * 2.55
			var finish := way(-lean * rng.randf_range(0.3, 1.0)) * 2.3
			var high := mouth * rng.randf_range(1.5, 2.2) + side * lean * 0.3 + Vector3.UP * rng.randf_range(1.35, 1.9)
			limb(b, [start + Vector3.UP * (under(start) - 0.3), way(lean * 0.8) * 2.35 + Vector3.UP * 1.1, high, finish + Vector3.UP * 0.9], rng.randf_range(0.14, 0.27), 0.07)
		for k in 14:
			var turn := 0.9 + k * (TAU - 1.8) / 13.0
			var far := way(turn + rng.randf_range(-0.5, 0.5)) * rng.randf_range(3.0, 4.4)
			limb(b, [Vector3.UP * 2.2 + way(turn) * 0.4, way(turn + rng.randf_range(-0.2, 0.2)) * 1.7 + Vector3.UP * 1.65, way(turn) * 2.45 + Vector3.UP * 0.6, far + Vector3.UP * (under(far) - 0.25)], rng.randf_range(0.08, 0.30), 0.025, 10)
		for k in 30:
			var from := way(rng.randf_range(-0.8, 0.8)) * 2.1 + Vector3.UP * rng.randf_range(1.2, 1.75)
			limb(b, [from, from + Vector3(rng.randfn() * 0.15, -0.45, rng.randfn() * 0.15), from + Vector3(rng.randfn() * 0.2, -rng.randf_range(0.5, 0.95), rng.randfn() * 0.2)], 0.014, 0.003, 4)
		# La souche dont les racines sont nées.
		limb(b, [Vector3.UP * 1.9 - mouth * 0.4, Vector3.UP * 2.9 - mouth * 0.6, Vector3.UP * 3.7 - mouth * 0.9 + side * 0.3], 0.66, 0.36, 24)
		wood(b, bark)
		for k in 9:
			var turn := 1.1 + k * (TAU - 2.2) / 8.0
			block(way(turn) * 2.05, 0.55)

	## Voûte de matière creuse (glace ou sel), bosselée, ouverte vers l'eau.
	func dome(material: Material, rough: float, sharp: bool, tall: float) -> void:
		var at := func(u: float, v: float) -> Vector3:
			var gap := 0.95 * sqrt(maxf(1.0 - pow(v / 0.66, 2.0), 0.0))
			var turn := lerpf(gap, TAU - gap, u)
			var lift := v * 1.5
			var n := Vector3(cos(turn) * cos(lift), sin(lift), sin(turn) * cos(lift))
			var bump := noise.get_noise_3dv(n * 2.3) * rough + noise.get_noise_3dv(n * 7.0) * rough * 0.35
			if sharp:
				bump = snappedf(bump, 0.07)
			var out := way(turn) * 2.45 * cos(lift) * (1.0 + bump)
			return out + Vector3.UP * (under(out) * (1.0 - v) - 0.2 + tall * sin(lift) * (1.0 + bump))
		var never := func(_u: float, _v: float) -> bool: return false
		add(shell(at, never, 110, 44, 0.34), material)
		for k in 10:
			var turn := 1.1 + k * (TAU - 2.2) / 9.0
			block(way(turn) * 2.15, 0.55)

	func ice() -> void:
		var glass := Matter.ice()
		var snow := Matter.snow()
		dome(glass, 0.34, false, 2.25)
		for k in 26:
			var turn := rng.randf_range(0.8, TAU - 0.8)
			var big := rng.randf_range(0.2, 0.65)
			stone(Matter.lump(100 + k % 4, 0.22, k % 3 == 0), snow if k % 2 else glass, way(turn) * rng.randf_range(2.3, 3.3), Vector3(big, big * 0.6, big), 0.35)
		# Congère sur le dos.
		for k in 9:
			var turn := rng.randf_range(1.4, TAU - 1.4)
			add(Matter.lump(120 + k % 3, 0.2), snow, way(turn) * rng.randf_range(0.2, 1.1) + Vector3.UP * rng.randf_range(1.85, 2.1), Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(0.9, 0.22, 0.7)))
		# Stalactites à la lèvre de l'entrée.
		var b := Shapes.Builder.new()
		for k in 34:
			var turn := rng.randf_range(-0.85, 0.85)
			var high := 2.25 * 0.66 * sqrt(maxf(1.0 - pow(turn / 0.95, 2.0), 0.0))
			var from := way(turn) * 2.25 * cos(asin(clampf(high / 2.25, 0.0, 1.0))) + Vector3.UP * (high + 0.05)
			var long := rng.randf_range(0.08, 0.55)
			Shapes.tube(b, PackedVector3Array([from, from + Vector3.DOWN * long * 0.5, from + Vector3.DOWN * long]), PackedFloat32Array([0.045, 0.022, 0.002]), 7)
		add(b.commit(ArrayMesh.new()), glass)

	func salt() -> void:
		var crust := Matter.salt()
		dome(crust, 0.26, false, 1.95)
		var clusters: Array[ArrayMesh] = []
		for k in 4:
			clusters.append(Matter.crystals(rng))
		for k in 34:
			var turn := rng.randf_range(1.0, TAU - 1.0)
			var high := rng.randf()
			var lift := high * 1.35
			var at := way(turn) * 2.45 * cos(lift) + Vector3.UP * (1.95 * sin(lift) - 0.1)
			var up := (at - Vector3.UP * 0.4).normalized()
			var basis := Basis(Quaternion(Vector3.UP, up))
			add(clusters[k % 4], crust, at, basis.scaled_local(Vector3.ONE * rng.randf_range(0.12, 0.32) * (1.3 - high * 0.6)))
		for k in 30:
			var turn := rng.randf_range(0.7, TAU - 0.7)
			var spot := way(turn) * rng.randf_range(2.4, 4.0)
			var big := rng.randf_range(0.25, 0.8)
			stone(clusters[k % 4], crust, spot, Vector3(big, big, big), 0.52, 0.12)

	## L'entrée d'une galerie : boisage pourri, planches, déblais entassés dessus, un bout de voie.
	func adit() -> void:
		var timber := skin(7, 1.8, 0.3, Vector3(1.25, 0.95, 0.68))
		var rock := skin(2, 0.55, 0.3, Vector3(1.25, 1.1, 1.0))
		var rust := skin(5, 1.2, 0.0, Vector3(0.45, 0.24, 0.15))
		var b := Shapes.Builder.new()
		for frame in 4:
			var along := 1.8 - frame * 1.15
			var lean := rng.randfn() * 0.08
			var posts: Array[Vector3] = []
			for s: float in [-1.0, 1.0]:
				var foot := mouth * along + side * s * 1.55
				foot.y = under(foot) - 0.3
				var head := mouth * (along + lean) + side * s * 1.35 + Vector3.UP * (1.95 + rng.randfn() * 0.08)
				limb(b, [foot, head], 0.15, 0.14, 7)
				posts.append(head)
				block(mouth * along + side * s * 1.75, 0.45)
			limb(b, [posts[0] - side * 0.35 + Vector3.UP * 0.1, (posts[0] + posts[1]) * 0.5 + Vector3.UP * (0.06 - rng.randf() * 0.22), posts[1] + side * 0.35 + Vector3.UP * 0.12], 0.17, 0.16, 7)
		wood(b, timber)
		var plank := BoxMesh.new()
		plank.size = Vector3.ONE
		for k in 17:
			var x := -1.7 + k * 0.21 + rng.randfn() * 0.03
			var long := rng.randf_range(2.6, 4.2)
			add(plank, timber, side * x + mouth * (-0.4 + rng.randfn() * 0.3) + Vector3.UP * (2.22 + rng.randfn() * 0.05), Basis.looking_at(mouth.rotated(Vector3.UP, rng.randfn() * 0.04)).scaled_local(Vector3(0.18, 0.06, long)))
		# Parois de planches disjointes.
		for s: float in [-1.0, 1.0]:
			for k in 6:
				add(plank, timber, side * s * 1.66 + mouth * (0.2 - k * 0.02) + Vector3.UP * (0.2 + k * 0.34), Basis.looking_at(mouth.rotated(Vector3.UP, rng.randfn() * 0.03)).scaled_local(Vector3(0.05, 0.22, rng.randf_range(2.4, 3.6))))
		var lumps: Array[ArrayMesh] = land._remains.rocks
		# Le talus qui a englouti la galerie, sauf sa bouche.
		for k in 520:
			var x := rng.randfn(0.0, 1.9)
			var along := rng.randf_range(-4.2, 0.9)
			var high := maxf(3.4 - x * x * 0.24 - pow(along + 1.4, 2.0) * 0.14, 0.2)
			var y := rng.randf() * high
			if absf(x) < 2.0 and y < 2.5 and along > -2.9:
				y = 2.55 + rng.randf() * maxf(high - 2.55, 0.1)
				if absf(x) > 1.85:
					y = rng.randf() * high
			var spot := side * x + mouth * along
			var big := rng.randf_range(0.14, 0.55)
			var basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0.0))
			add(lumps[k % lumps.size()], rock, spot + Vector3.UP * (under(spot) * 0.6 + y), basis.scaled_local(Vector3(big, big * 0.7, big)))
		for k in 10:
			var turn := 1.6 + k * (TAU - 3.2) / 9.0
			block(way(turn) * 2.3, 0.7)
		var rails := Shapes.Builder.new()
		for s: float in [-0.34, 0.34]:
			limb(rails, [mouth * 1.0 + side * s + Vector3.UP * 0.06, mouth * 3.2 + side * s + Vector3.UP * (under(mouth * 3.2) + 0.06), mouth * 4.6 + side * s * 2.2 + Vector3.UP * (under(mouth * 4.6) + 0.35)], 0.04, 0.04, 6)
		wood(rails, rust)

	## Orgues de basalte écartées par le gel : une grotte à piliers, des fûts tombés pour toit.
	func columns() -> void:
		var basalt := skin(2, 0.9, 0.65, Vector3(2.1, 2.15, 2.3))
		var shafts: Array[ArrayMesh] = []
		for k in 4:
			var tool := SurfaceTool.new()
			var shaft := CylinderMesh.new()
			shaft.radial_segments = 6
			shaft.rings = 3
			shaft.top_radius = rng.randf_range(0.9, 1.05)
			shaft.bottom_radius = 1.0
			shaft.height = 1.0
			tool.create_from(shaft, 0)
			tool.deindex()
			tool.generate_normals()
			shafts.append(tool.commit())
		var put := func(at: Vector3, high: float, thick: float, lean: Vector3, k: int) -> void:
			var basis := Basis.from_euler(lean) * Basis(Vector3.UP, rng.randf() * 1.0)
			add(shafts[k % 4], basalt, at + Vector3.UP * (high * 0.5 + under(at) - 0.35), basis.scaled_local(Vector3(thick, high, thick)))
		for k in 170:
			var turn := rng.randf_range(0.62, TAU - 0.62)
			var far := 2.0 + pow(rng.randf(), 1.6) * 1.7
			var high := maxf((4.2 - far) * rng.randf_range(0.6, 1.45), 0.25) * (1.0 + 0.5 * maxf(-cos(turn), 0.0))
			put.call(way(turn) * far, high + 0.4, rng.randf_range(0.24, 0.36), Vector3(rng.randfn() * 0.04, 0.0, rng.randfn() * 0.04), k)
		for k in 9:
			var along := -2.3 + k * 0.44
			var basis := Basis.looking_at(Vector3.UP, mouth) * Basis(Vector3.UP, 0.0)
			var lie := Basis(Quaternion(Vector3.UP, side.rotated(Vector3.UP, rng.randfn() * 0.12)))
			basis = lie
			add(shafts[k % 4], basalt, mouth * along + side * rng.randfn() * 0.25 + Vector3.UP * (2.25 + rng.randfn() * 0.14), basis.scaled_local(Vector3(0.28, rng.randf_range(4.2, 5.2), 0.28)))
		for k in 16:
			var turn := rng.randf_range(0.3, TAU - 0.3)
			var at := way(turn) * rng.randf_range(3.6, 5.0)
			var lie := Basis(Quaternion(Vector3.UP, way(rng.randf() * TAU)))
			add(shafts[k % 4], basalt, at + Vector3.UP * (under(at) + 0.1), lie.scaled_local(Vector3(0.26, rng.randf_range(0.5, 1.6), 0.26)))
		for k in 10:
			var turn := 1.0 + k * (TAU - 2.0) / 9.0
			block(way(turn) * 2.3, 0.6)

	## Une coque de métal retournée : tôles rongées, membrures, proue ouverte vers l'eau.
	func wreck() -> void:
		var rust := skin(5, 0.9, 0.45, Vector3(1.15, 0.50, 0.26))
		var dark := skin(5, 1.4, 0.2, Vector3(0.62, 0.30, 0.18))
		var half := func(v: float) -> float: return 1.95 * sqrt(clampf(v * 2.2 + 0.08, 0.0, 1.0))
		var at := func(u: float, v: float) -> Vector3:
			var turn := (u - 0.5) * PI * 1.06
			var wide: float = half.call(v)
			var along := lerpf(-3.0, 2.0, v)
			var dent := 1.0 + 0.16 * noise.get_noise_2d(u * 7.0, v * 7.0)
			var out := mouth * along + side * sin(turn) * wide * dent
			var high := pow(maxf(cos(turn), 0.0), 0.7) * wide * 0.98 * dent
			return out + Vector3.UP * (high + under(out) * (1.0 - absf(cos(turn))) - 0.15)
		var open := func(u: float, v: float) -> bool:
			var rot := noise.get_noise_2d(u * 16.0, v * 16.0)
			return (rot > 0.30 and v > 0.12) or (v > 0.9 and noise.get_noise_2d(u * 30.0, 4.0) > 0.0)
		var hull := add(shell(at, open, 120, 80, 0.05), rust)
		var b := Shapes.Builder.new()
		for rib in 8:
			var v := 0.06 + rib * 0.135
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k in 33:
				var u := k / 32.0
				var p: Vector3 = at.call(u, minf(v, 1.0))
				path.append(p * Vector3(1.012, 1.02, 1.012))
				radii.append(0.055)
			Shapes.tube(b, path, radii, 8)
		var keel := PackedVector3Array()
		var keel_radii := PackedFloat32Array()
		for k in 17:
			keel.append(at.call(0.5, k / 16.0) + Vector3.UP * 0.05)
			keel_radii.append(0.10)
		keel.append(keel[-1] + mouth * 0.7 + Vector3.UP * 0.1)
		keel_radii.append(0.03)
		Shapes.tube(b, keel, keel_radii, 9)
		limb(b, [side * 2.3 + mouth * 1.4 + Vector3.UP * (under(side * 2.3 + mouth * 1.4) - 0.2), side * 2.6 + mouth * 2.4 + Vector3.UP * 0.9, side * 2.0 + mouth * 3.6 + Vector3.UP * (under(side * 2.0 + mouth * 3.6) - 0.1)], 0.08, 0.06, 8)
		wood(b, dark)
		for k in 6:
			var spot := side * (-1.0 if k % 2 else 1.0) * rng.randf_range(2.3, 3.4) + mouth * rng.randf_range(-2.0, 2.6)
			var wide := rng.randf_range(0.3, 0.8)
			add(Matter.crust(300 + k, 0.05), rust, spot + Vector3.UP * (under(spot) + 0.02), Basis.from_euler(Vector3(rng.randfn() * 0.2, rng.randf() * TAU, rng.randfn() * 0.2)).scaled_local(Vector3(wide, 1.0, wide * 0.7)))
		if float(Place.get_value("ivy")) > 0.0:
			land._remains._creepers(hull, hull.mesh, roundi(1100.0 * float(Place.get_value("ivy"))))
		for k in 6:
			var along := -2.7 + k * 0.85
			for s: float in [-1.0, 1.0]:
				var v := clampf((along + 3.0) / 5.0, 0.0, 1.0)
				block(mouth * along + side * s * float(half.call(v)), 0.35)
		block(-mouth * 2.9, 0.5)

	## Une citerne couchée, à moitié bue par la vase, le fond arraché.
	func tank() -> void:
		var rust := skin(5, 0.7, 0.1, Vector3(1.0, 0.56, 0.32))
		var dark := skin(5, 1.4, 0.0, Vector3(0.30, 0.20, 0.14))
		var at := func(u: float, v: float) -> Vector3:
			var turn := u * TAU
			var along := lerpf(-3.4, 1.8, v)
			var radius := 1.85 * (1.0 + 0.06 * noise.get_noise_2d(cos(turn) * 3.0 + v * 4.0, sin(turn) * 3.0))
			if v > 0.999:
				along += noise.get_noise_2d(turn * 5.0, 1.0) * 1.2
			return mouth * along + side * sin(turn) * radius + Vector3.UP * (cos(turn) * radius + 0.85)
		var open := func(u: float, v: float) -> bool:
			return noise.get_noise_2d(u * 14.0, v * 12.0) > 0.38 and v > 0.45
		add(shell(at, open, 120, 56, 0.06), rust)
		var b := Shapes.Builder.new()
		for ring: float in [0.04, 0.34, 0.66, 0.93]:
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k in 49:
				var p: Vector3 = at.call(k / 48.0, ring)
				path.append(p + (p - mouth * p.dot(mouth) - Vector3.UP * 0.85) * 0.02)
				radii.append(0.085)
			Shapes.tube(b, path, radii, 9)
		# Fond bombé à l'arrière.
		for k in 9:
			var deep := 1.0 - k / 9.0
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for s in 49:
				var turn := s / 48.0 * TAU
				path.append(-mouth * (3.45 + 0.4 * (1.0 - deep * deep)) + (side * sin(turn) + Vector3.UP * cos(turn)) * 1.8 * deep + Vector3.UP * 0.85)
				radii.append(0.14)
			Shapes.tube(b, path, radii, 8)
		limb(b, [mouth * -2.0 + Vector3.UP * 2.7, mouth * -2.0 + Vector3.UP * 3.4, mouth * -0.9 + Vector3.UP * 3.5, side * 3.0 + Vector3.UP * (under(side * 3.0) - 0.2)], 0.17, 0.17, 12)
		wood(b, dark)
		for k in 8:
			var spot := side * (-1.0 if k % 2 else 1.0) * rng.randf_range(1.9, 3.0) + mouth * rng.randf_range(-3.0, 2.8)
			var wide := rng.randf_range(0.4, 1.0)
			add(Matter.crust(330 + k, 0.08), skin(5, 1.4, 0.0, Vector3(0.10, 0.08, 0.06)), spot + Vector3.UP * (under(spot) - 0.01), Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(wide, 1.0, wide * 0.6)))
		for k in 7:
			var along := -3.0 + k * 0.75
			for s: float in [-1.0, 1.0]:
				block(mouth * along + side * s * 1.75, 0.4)
		block(-mouth * 3.5, 1.0)

	## Des pans de béton tombés les uns contre les autres.
	func ruin() -> void:
		var concrete := skin(2, 0.5, 0.35, Vector3(0.75, 0.78, 0.72))
		var lumps: Array[ArrayMesh] = []
		for k in 4:
			lumps.append(Matter.lump(400 + k, 0.10, true, 9, 12))
		var panels: Array = [
			[side * 1.9, Vector3(0.22, 1.7, 2.2), -0.38],
			[-side * 1.9, Vector3(0.22, 1.5, 2.0), 0.44],
			[-mouth * 2.0, Vector3(2.0, 1.5, 0.22), 0.0],
		]
		for panel: Array in panels:
			var at: Vector3 = panel[0]
			var basis := Basis(mouth, float(panel[2])) * Basis.looking_at(mouth)
			add(lumps[0], concrete, at + Vector3.UP * 0.9, basis.scaled_local(panel[1]))
		add(lumps[1], concrete, Vector3.UP * 2.35 - mouth * 0.2, Basis(mouth, 0.10) * Basis.looking_at(mouth).scaled_local(Vector3(2.6, 0.24, 2.4)))
		for k in 40:
			var turn := rng.randf_range(0.8, TAU - 0.8)
			var big := rng.randf_range(0.15, 0.6)
			stone(lumps[k % 4], concrete, way(turn) * rng.randf_range(2.2, 3.8), Vector3(big, big * 0.55, big), 0.3)
		var b := Shapes.Builder.new()
		for k in 18:
			var from := Vector3.UP * 2.3 + side * rng.randf_range(-2.4, 2.4) + mouth * rng.randf_range(1.2, 2.2)
			limb(b, [from, from + mouth * 0.4 + Vector3.DOWN * 0.2, from + mouth * 0.5 + Vector3(rng.randfn() * 0.2, -rng.randf_range(0.3, 0.9), 0.0)], 0.022, 0.012, 5)
		wood(b, skin(5, 1.0, 0.0, Vector3(0.6, 0.28, 0.14)))
		for k in 10:
			var turn := 1.0 + k * (TAU - 2.0) / 9.0
			block(way(turn) * 2.2, 0.55)
