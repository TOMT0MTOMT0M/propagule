extends RefCounted
## Les gîtes propres à un lieu. Chacun laisse au centre la place du corps et une entrée vers la
## rivière (`den.mouth`) : souche creuse, tronc couché, racines, grotte de glace ou de sel, galerie de
## mine, orgues de basalte, coque échouée, citerne crevée, dalles effondrées.

const Shapes := preload("shapes.gd")
const Place := preload("place.gd")
const Matter := preload("matter.gd")

## Rayon couvert autour du centre, et hauteur du toit de chaque gîte au-dessus de son plancher.
const COVER := 2.0
const ROOF := {
	"roots": 2.0, "stump": 2.2, "log": 2.4, "ice": 2.1, "salt": 1.8,
	"adit": 2.25, "columns": 2.2, "wreck": 1.75, "tank": 2.5, "ruin": 1.9,
}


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
	_make_room(land, den)
	kit.call(String(Place.get_value("shelter")))
	kit.file_walls()


## L'abri du gîte pour la météo : centre x, z, rayon, hauteur du toit (repère du monde).
static func cover(den: Node3D) -> Vector4:
	var at := den.global_position
	return Vector4(at.x, at.z, COVER, at.y + float(ROOF[String(Place.get_value("shelter"))]))


## Le décor semé avant que le gîte ait sa place s'efface devant lui et devant son entrée.
static func _make_room(land: Node3D, den: Node3D) -> void:
	var spots := [[den.place, 3.6], [den.place + den.mouth * 3.4, 2.2]]
	for spot: Array in spots:
		land._remains.clear(spot[0], spot[1])
	for child in land.get_children():
		if child.has_method("clear") and child != land._remains:
			for spot: Array in spots:
				child.clear(spot[0], spot[1])


class Kit:
	var land: Node3D
	var den: Node3D
	var mouth: Vector3
	var side: Vector3
	var rng := RandomNumberGenerator.new()
	var noise := FastNoiseLite.new()
	## Emprises des pierres déjà posées contre le gîte : x, z, rayon.
	var laid: Array[Vector3] = []
	## Pierres déjà rangées parmi les solides du décor.
	var filed := {}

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

	## Fer et tôle rouillés (voir `remains.gd`, `metal`).
	func iron(tiles: float, moss: float, wear: float) -> ShaderMaterial:
		return land._remains.metal(tiles, moss, wear)

	func add(mesh: Mesh, material: Material, at := Vector3.ZERO, basis := Basis.IDENTITY) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.transform = Transform3D(basis, at)
		den.add_child(node)
		return node

	## Posé sur le relief, enfoncé d'une part `sink` de sa hauteur, penché comme le sol. Deux
	## pierres ne se traversent pas : la seconde est abandonnée.
	func stone(mesh: Mesh, material: Material, at: Vector3, size: Vector3, sink := 0.3, lean := 0.12) -> MeshInstance3D:
		var turn := Basis.from_euler(Vector3(rng.randfn() * lean, rng.randf() * TAU, rng.randfn() * lean))
		var wide := maxf(size.x, size.z)
		for other in laid:
			if Vector2(at.x, at.z).distance_to(Vector2(other.x, other.y)) < (wide + other.z) * 0.85:
				return null
		laid.append(Vector3(at.x, at.z, wide))
		var frame: Transform3D = land._remains.seat(den.place + Vector2(at.x, at.z), wide)
		at.y = frame.origin.y - den.position.y + size.y * (0.55 - sink)
		var spot := Transform3D(frame.basis * turn.scaled_local(size), at)
		# Posé sur rien, jamais : le contour bas entre en terre.
		var world := Transform3D(spot.basis, den.position + at)
		spot.origin.y -= land._remains.daylight(mesh, world, 0.02 + 0.04 * wide)
		world.origin.y = den.position.y + spot.origin.y
		var node := add(mesh, material, spot.origin, spot.basis)
		land._remains.obstacles.stone(mesh, world, node)
		filed[node] = true
		return node

	## La paroi, lue sur ce qui vient d'être bâti : un solide creux, ouvert à l'entrée.
	func file_walls() -> void:
		var points := PackedVector3Array()
		for child in den.get_children():
			var node := child as MeshInstance3D
			if node == null or filed.has(node):
				continue
			var frame: Transform3D = den.transform * node.transform
			var box := node.mesh.get_aabb()
			# Ni les menus morceaux, ni les plaques à plat : elles n'arrêtent personne.
			if box.size.length() * frame.basis.x.length() < 0.6 or (frame * box).size.y < 0.2:
				continue
			var raw: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var some := PackedVector3Array()
			if raw.size() < 200:
				# Fût ou planche : des sommets aux deux bouts seulement, on suit ses arêtes.
				for i in 8:
					for bit: int in [1, 2, 4]:
						if i & bit == 0:
							for k in 6:
								some.append(box.get_endpoint(i).lerp(box.get_endpoint(i | bit), k / 5.0))
			else:
				for i in range(0, raw.size(), maxi(raw.size() / 1200, 1)):
					some.append(raw[i])
			points.append_array(frame * some)
		land._remains.obstacles.flush()
		land._remains.obstacles.den(den.place, den.mouth, points, den)

	## Galets et petits blocs au pied d'une paroi, pour qu'elle sorte d'une base et non d'un trait.
	func scree(material: Material, from: float, far: float, count: int, big: float) -> void:
		for k in count:
			var turn := rng.randf_range(from, TAU - from)
			var size := big * rng.randf_range(0.35, 1.0)
			var lumps: Array[ArrayMesh] = land._remains.pebbles
			stone(lumps[k % lumps.size()], material, way(turn) * (far + rng.randf_range(-0.15, 0.55)), Vector3(size, size * 0.8, size))

	## Plaque couchée à plat sur la pente.
	func lay(mesh: Mesh, material: Material, at: Vector3, size: Vector3) -> void:
		var frame: Transform3D = land._remains.seat(den.place + Vector2(at.x, at.z), maxf(size.x, size.z), 1.0)
		at.y = frame.origin.y - den.position.y + 0.01
		add(mesh, material, at, frame.basis * Basis(Vector3.UP, rng.randf() * TAU).scaled_local(size))

	## Matière calculée de ce gîte (voir `matter.gd`, `den_wall`).
	func wall(shader: Shader) -> ShaderMaterial:
		var out := Matter.den_wall(shader, den.position, mouth)
		out.set_shader_parameter("dice", land._remains.dice())
		return out

	## Un ajout qui ne pèse ni sur les collisions ni sur la forme de l'abri.
	func dress(mesh: Mesh, material: Material, at := Vector3.ZERO, basis := Basis.IDENTITY) -> void:
		filed[add(mesh, material, at, basis)] = true

	## Coque entre deux surfaces (dehors, dedans), trouée là où `open` le dit. `at` rend le point de
	## la peau extérieure pour (u, v) entre 0 et 1.
	func shell(
		at: Callable, open: Callable, columns: int, rows: int, thick: float, calm := 0
	) -> ArrayMesh:
		var b := Shapes.Builder.new()
		var points: Array[Vector3] = []
		var normals: Array[Vector3] = []
		var centre := Vector3(0.0, 0.3, 0.0)
		var outward := 0.0
		for j in rows + 1:
			for i in columns + 1:
				var u := float(i) / columns
				var v := float(j) / rows
				var here: Vector3 = at.call(u, v)
				var du: Vector3 = at.call(u + 0.004, v) - at.call(u - 0.004, v)
				var dv: Vector3 = at.call(u, v + 0.004) - at.call(u, v - 0.004)
				var n := du.cross(dv)
				if n.length_squared() > 1e-12:
					n = n.normalized()
					outward += n.dot((here - centre).normalized())
				points.append(here)
				normals.append(n)
		# Un seul sens pour toute la coque : juger point par point retournait les ressauts.
		for k in normals.size():
			normals[k] = normals[k] * signf(outward)
			if normals[k].length_squared() < 0.5:
				normals[k] = Vector3.UP
		# La peau du dedans s'écarte le long de normales adoucies (`calm` voisins) : suivant chaque
		# bosse, elle se repliait sur elle-même en facettes.
		var inward := normals.duplicate()
		if calm > 0:
			var across := normals.duplicate()
			for j in rows + 1:
				for i in columns + 1:
					var sum := Vector3.ZERO
					for di in range(-calm, calm + 1):
						sum += normals[j * (columns + 1) + clampi(i + di, 0, columns)]
					across[j * (columns + 1) + i] = sum
			for j in rows + 1:
				for i in columns + 1:
					var sum := Vector3.ZERO
					for dj in range(-calm, calm + 1):
						sum += across[clampi(j + dj, 0, rows) * (columns + 1) + i]
					var k := j * (columns + 1) + i
					sum = sum.normalized()
					# Une bosse repliée ne renvoie pas la peau vers le dehors.
					inward[k] = sum if sum.dot(points[k] - centre) > 0.0 else -sum
		for layer in 2:
			var flip := 1.0 if layer == 0 else -1.0
			for k in points.size():
				var deep := 0.0 if layer == 0 else thick
				var tone := 1.0 if layer == 0 else 0.4
				var n: Vector3 = normals[k] if layer == 0 else inward[k]
				b.point(points[k] - n * deep, n * flip, Vector2.ZERO, Color(tone, tone, tone))
		var count := points.size()
		var stride := columns + 1
		var holes := {}
		for j in rows:
			for i in columns:
				if open.call((i + 0.5) / columns, (j + 0.5) / rows):
					holes[Vector2i(i, j)] = true
		if not holes.is_empty():
			_ground_only(points, holes, columns, rows)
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
		Shapes.compact(b)
		return b.commit(ArrayMesh.new())

	## Les lambeaux de paroi qui ne tiennent plus au sol tombent avec les trous.
	func _ground_only(points: Array[Vector3], holes: Dictionary, columns: int, rows: int) -> void:
		var held := {}
		var queue: Array[Vector2i] = []
		for j in rows:
			for i in columns:
				var cell := Vector2i(i, j)
				var p := points[j * (columns + 1) + i]
				if not holes.has(cell) and p.y < under(p) + 0.12:
					held[cell] = true
					queue.append(cell)
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_back()
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next := cell + step
				next.x = posmod(next.x, columns)
				if next.y < 0 or next.y >= rows or held.has(next) or holes.has(next):
					continue
				# Les deux bords en u ne se touchent que sur les coques fermées.
				var row := next.y * (columns + 1)
				if absi(next.x - cell.x) > 1 and points[row].distance_to(points[row + columns]) > 0.3:
					continue
				held[next] = true
				queue.append(next)
		if held.is_empty():
			return
		for j in rows:
			for i in columns:
				if not held.has(Vector2i(i, j)):
					holes[Vector2i(i, j)] = true

	## Racine ou branche le long de quelques points : elle s'amincit, serpente, se cannelle et
	## s'évase là où elle entre en terre. `rough` bas : bois équarri ou métal.
	func limb(b: Shapes.Builder, points: Array, from: float, to: float, sides := 16, rough := 1.0, square := 0.0) -> PackedVector3Array:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k in points.size() - 1:
			var p0: Vector3 = points[maxi(k - 1, 0)]
			var p1: Vector3 = points[k]
			var p2: Vector3 = points[k + 1]
			var p3: Vector3 = points[mini(k + 2, points.size() - 1)]
			var steps := clampi(int(p1.distance_to(p2) / maxf(from * 0.3, 0.05)), 6, 22)
			for n in steps:
				path.append(p1.cubic_interpolate(p2, p0, p3, float(n) / steps))
		path.append(points[-1])
		var run := from * 23.0
		var bent := PackedVector3Array()
		for k in path.size():
			var t := float(k) / (path.size() - 1)
			if k > 0:
				run += path[k].distance_to(path[k - 1])
			# Deux ondulations : le coude et le tremblé. Les bouts restent où on les a mis.
			var sway := Vector3(noise.get_noise_1d(run * 2.2), noise.get_noise_1d(run * 2.2 + 31.0), noise.get_noise_1d(run * 2.2 + 67.0))
			sway += Vector3(noise.get_noise_1d(run * 6.0 + 9.0), noise.get_noise_1d(run * 6.0 + 49.0), noise.get_noise_1d(run * 6.0 + 83.0)) * 0.2
			var at := path[k] + sway * from * 0.4 * rough * minf(minf(t, 1.0 - t) * 6.0, 1.0)
			var girth := lerpf(from, to, pow(t, 0.8)) * (1.0 + 0.12 * rough * noise.get_noise_1d(run * 2.5 + 5.0))
			# Collet évasé contre la terre.
			var near := 1.0 - smoothstep(0.0, 0.45, at.y - under(at))
			girth *= 1.0 + 0.7 * near * smoothstep(0.5, 0.9, t) * rough * float(to > from * 0.08)
			bent.append(at)
			radii.append(girth)
		Shapes.gnarl(b, bent, radii, maxi(sides if sides < 12 else sides + 8, 6), noise, 0.55 * rough, square)
		return bent

	## Racines secondaires qui quittent la principale, tombent et se plantent, puis leur chevelu.
	func rootlets(b: Shapes.Builder, path: PackedVector3Array, radius: float, count: int) -> void:
		for k in count:
			var i := rng.randi_range(path.size() / 5, path.size() - 3)
			var from := path[i]
			var along := (path[i + 1] - path[i - 1]).normalized()
			var off := along.cross(Vector3.UP).normalized() * (1.0 if k % 2 else -1.0)
			var reach := rng.randf_range(0.35, 1.1)
			var far := from + off * reach + along * rng.randf_range(-0.2, 0.5) * reach
			far.y = minf(under(far) - 0.08, from.y - 0.1)
			var mid := from.lerp(far, 0.5) + off * 0.12 + Vector3.UP * rng.randf_range(0.02, 0.2)
			var thick := radius * rng.randf_range(0.25, 0.45)
			var made := limb(b, [from, mid, far], thick, 0.004, 7)
			for hair in 3:
				var at := made[rng.randi_range(1, made.size() - 2)]
				var end := at + Vector3(rng.randfn() * 0.22, -rng.randf_range(0.1, 0.4), rng.randfn() * 0.22)
				limb(b, [at, at.lerp(end, 0.5) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.06, end], thick * 0.22, 0.002, 6)

	func wood(b: Shapes.Builder, material: Material) -> void:
		b.uvs.resize(b.vertices.size())
		add(b.commit(ArrayMesh.new()), material)

	## Chapeaux en console, en étage sur l'écorce.
	func brackets(at: Vector3, out: Vector3, count: int, color: Color) -> void:
		var flesh := Matter.mineral(color, color.darkened(0.55), 0.7, 3.0, 0.5)
		var disc := Shapes.boulder(71, 0.18, 0, 2, false)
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
			# Des plaques d'écorce, pas des lattes : les sillons se rompent le long du tronc.
			var furrow := 0.6 * noise.get_noise_3d(cos(turn) * 14.0, along * 0.9, sin(turn) * 14.0) + 0.5 * noise.get_noise_3d(cos(turn) * 24.0, along * 4.0, sin(turn) * 24.0)
			var swell := noise.get_noise_3d(cos(turn) * 3.0, along * 0.9, sin(turn) * 3.0)
			return (1.72 + 0.14 * maxf(-along - 1.0, 0.0) / 2.6) * (1.0 + 0.09 * furrow + 0.14 * swell)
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
		add(shell(at, never, 180, 64, thick), bark)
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
			# Chicots de branches cassées.
			var out := (side * sin(turn) + Vector3.UP * cos(turn)).normalized()
			var stub := rng.randf_range(0.35, 0.9)
			limb(b, [from - out * 0.3, from + out * stub * 0.5, from + out * stub - mouth * stub * 0.3], rng.randf_range(0.16, 0.28), 0.06)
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
		var earth := wall(Matter.DenEarthShader)
		var cobble := skin(2, 1.6, 0.0, Vector3(1.5, 1.3, 1.05))
		var bark := skin(7, 1.6, 0.6, Vector3(0.95, 0.82, 0.68))
		var at := func(u: float, v: float, calm := false) -> Vector3:
			var gap := 0.85 * sqrt(maxf(1.0 - pow(v / 0.62, 2.0), 0.0))
			var turn := lerpf(gap, TAU - gap, u)
			var lift := maxf(v, 0.0) * 1.45
			var bump := (
				1.0
				+ 0.30 * noise.get_noise_3d(cos(turn) * 2.0, v * 2.0, sin(turn) * 2.0)
				+ 0.13 * noise.get_noise_3d(cos(turn) * 8.0, v * 8.0, sin(turn) * 8.0)
			)
			# La peau seule : vers le sommet ses bosses s'aplanissent, resserrées là elles se
			# repliaient en facettes. Les racines du dos gardent leur place.
			if calm:
				bump = lerpf(bump, 1.0, smoothstep(0.6, 0.95, v))
			var out := way(turn) * 2.35 * bump * cos(minf(lift, 1.5))
			return out + Vector3.UP * (under(out) * (1.0 - v) - 0.2 + 2.1 * sin(minf(lift, 1.45)) * bump)
		var never := func(_u: float, _v: float) -> bool: return false
		var lined := func(u: float, v: float) -> Vector3: return at.call(u, v, true)
		add(shell(lined, never, 96, 36, 0.35, 5), earth)
		var b := Shapes.Builder.new()
		# Grosses racines qui enjambent l'entrée.
		for k in 5:
			var lean := -1.0 if k % 2 == 0 else 1.0
			var start := way(lean * rng.randf_range(0.75, 1.05)) * 2.55
			var finish := way(-lean * rng.randf_range(0.3, 1.0)) * 2.3
			var high := mouth * rng.randf_range(1.5, 2.2) + side * lean * 0.3 + Vector3.UP * rng.randf_range(1.35, 1.9)
			var knee := way(lean * 0.8) * 2.35
			var thick := rng.randf_range(0.13, 0.25)
			var arch := limb(b, [finish + Vector3.UP * 0.9, high, knee + Vector3.UP * (under(knee) * 0.5 + 1.1), start + Vector3.UP * (under(start) - 0.35)], thick * 0.7, thick, 20)
			rootlets(b, arch, thick, 3)
		# Celles du dos épousent la motte, puis courent au sol et plongent.
		for k in 13:
			var turn := 1.0 + k * (TAU - 2.0) / 12.0 + rng.randf_range(-0.15, 0.15)
			var thick := rng.randf_range(0.07, 0.22)
			var points := []
			for v: float in [0.98, 0.76, 0.52, 0.30, 0.12]:
				var gap := 0.85 * sqrt(maxf(1.0 - pow(v / 0.62, 2.0), 0.0))
				turn += rng.randf_range(-0.16, 0.16)
				var here: Vector3 = at.call(clampf((turn - gap) / (TAU - 2.0 * gap), 0.02, 0.98), v)
				points.append(here + (here - Vector3.UP * 0.3).normalized() * thick * 0.45)
			var far := way(turn + rng.randf_range(-0.4, 0.4)) * rng.randf_range(3.2, 4.5)
			var run := ((points[-1] as Vector3) + far) * 0.5
			points.append(run + Vector3.UP * (under(run) + thick * 0.2 - run.y))
			points.append(far + Vector3.UP * (under(far) - 0.3))
			var made := limb(b, points, thick * 1.15, 0.018, 18)
			rootlets(b, made, thick, 4)
		# Chevelu qui pend sous les arches.
		for k in 44:
			var from := way(rng.randf_range(-0.8, 0.8)) * 2.1 + Vector3.UP * rng.randf_range(1.2, 1.75)
			limb(b, [from, from + Vector3(rng.randfn() * 0.15, -0.3, rng.randfn() * 0.15), from + Vector3(rng.randfn() * 0.22, -rng.randf_range(0.4, 0.9), rng.randfn() * 0.22)], rng.randf_range(0.008, 0.022), 0.002, 6)
		# La souche dont les racines sont nées, cassée en échardes.
		var crown := Vector3.UP * 2.75 - mouth * 0.65
		limb(
			b,
			[Vector3.UP * 1.78 - mouth * 0.42, Vector3.UP * 2.25 - mouth * 0.52, crown],
			0.82,
			0.50,
			34
		)
		for k in 9:
			var turn := TAU * k / 9.0
			var rim := crown + Vector3(cos(turn), 0.0, sin(turn)) * 0.36
			limb(b, [rim - Vector3.UP * 0.2, rim + Vector3(cos(turn) * 0.08, rng.randf_range(0.15, 0.65), sin(turn) * 0.08)], 0.13, 0.008, 7, 0.8)
		wood(b, bark)
		# Terre et cailloux pris entre les racines.
		var lumps: Array[ArrayMesh] = land._remains.pebbles
		for k in 90:
			var turn := rng.randf_range(0.95, TAU - 0.95)
			var v := rng.randf_range(0.0, 0.6)
			var gap := 0.85 * sqrt(maxf(1.0 - pow(v / 0.62, 2.0), 0.0))
			var here: Vector3 = at.call(clampf((turn - gap) / (TAU - 2.0 * gap), 0.02, 0.98), v)
			var big := rng.randf_range(0.05, 0.17)
			add(
				lumps[k % lumps.size()],
				cobble if k % 4 == 0 else earth,
				here,
				(
					Basis
					. from_euler(Vector3(rng.randfn(), rng.randf() * TAU, rng.randfn()))
					. scaled_local(Vector3(big, big * 0.7, big))
				)
			)
		scree(earth, 0.95, 2.45, 46, 0.24)
		for k in 9:
			var turn := 1.1 + k * (TAU - 2.2) / 8.0
			block(way(turn) * 2.05, 0.55)
		_root_plate(lined, earth, bark)

	## Sous la souche : la motte qu'elle tient, des racines qui en partent sous le plafond et la
	## couvrent jusqu'au bord, et leur chevelu. Tirages à part : ceux des solides ne bougent pas.
	func _root_plate(at: Callable, earth: Material, bark: Material) -> void:
		var deco := RandomNumberGenerator.new()
		deco.seed = 5177
		var heart := Vector3.UP * 1.72 - mouth * 0.45
		dress(
			Shapes.boulder(61, 0.34, 0, 3, false),
			earth,
			heart,
			Basis.from_scale(Vector3(1.15, 0.36, 1.15))
		)
		for k in 26:
			var turn := TAU * k / 26.0 + deco.randf_range(-0.2, 0.2)
			var far := deco.randf_range(0.65, 1.05)
			var spot := (
				heart + Vector3(cos(turn) * far, deco.randf_range(-0.15, 0.2), sin(turn) * far)
			)
			var big := deco.randf_range(0.10, 0.28)
			var tumble := Basis.from_euler(
				Vector3(deco.randfn(), deco.randf() * TAU, deco.randfn())
			)
			dress(
				Shapes.boulder(62 + k % 4, 0.3, 3, 2, false),
				earth,
				spot,
				tumble.scaled_local(Vector3(big, big * 0.6, big))
			)
		var b := Shapes.Builder.new()
		# Point de la peau du dedans au cap `turn`, avancé de `out` dans le vide.
		var lining := func(turn: float, v: float, out: float) -> Vector3:
			var gap := 0.85 * sqrt(maxf(1.0 - pow(v / 0.62, 2.0), 0.0))
			var here: Vector3 = at.call(clampf((turn - gap) / (TAU - 2.0 * gap), 0.01, 0.99), v)
			return here - (here - Vector3.UP * 0.3).normalized() * (0.35 + out)
		# Elles partent du flanc de la souche et courent contre le plafond puis la paroi ; vers
		# l'entrée elles restent hautes.
		for k in 13:
			var turn := 0.25 + k * (TAU - 0.5) / 12.0 + deco.randf_range(-0.16, 0.16)
			var thick := deco.randf_range(0.04, 0.12)
			var side_of := Vector3(way(turn).x, 0.0, way(turn).z)
			var points := [heart + side_of * 0.45 - Vector3.UP * deco.randf_range(0.2, 0.5)]
			var low := 0.82 if turn < 1.1 or turn > TAU - 1.1 else deco.randf_range(0.28, 0.5)
			for step in 4:
				var v := lerpf(0.93, low, step / 3.0)
				points.append(lining.call(turn + deco.randf_range(-0.14, 0.14), v, thick * 0.35))
			limb(b, points, thick, 0.007, 10)
		# Radicelles en touffes, courbées, qui percent la terre et pendent.
		for tuft in 46:
			var turn := deco.randf_range(0.9, TAU - 0.9)
			var from: Vector3 = lining.call(turn, deco.randf_range(0.3, 0.92), -0.02)
			for k in deco.randi_range(4, 9):
				var long := deco.randf_range(0.04, 0.2)
				var lean := Vector3(deco.randfn(), 0.0, deco.randfn()) * 0.045
				var path := PackedVector3Array()
				var radii := PackedFloat32Array()
				var girth := deco.randf_range(0.0015, 0.0045)
				for n in 6:
					var t := n / 5.0
					var curl := Vector3(
						noise.get_noise_2d(n * 4.0, tuft * 9.0 + k),
						0.0,
						noise.get_noise_2d(n * 4.0, tuft * 9.0 + k + 40.0)
					)
					path.append(
						(
							from
							+ lean * sin(t * 2.2)
							+ curl * long * 0.3 * t
							+ Vector3.DOWN * long * t * t * 0.9
							+ Vector3.DOWN * long * 0.1 * t
						)
					)
					radii.append(girth * (1.0 - t * 0.8))
				Shapes.tube(b, path, radii, 4)
		b.uvs.resize(b.vertices.size())
		dress(b.commit(ArrayMesh.new()), bark)

	## Voûte de matière creuse (glace ou sel), bosselée et litée, ouverte vers l'eau. Rend sa peau
	## extérieure (u, v) pour y accrocher ce qui doit la toucher.
	func dome(material: Material, rough: float, beds: float, tall: float) -> Callable:
		var at := func(u: float, v: float) -> Vector3:
			var gap := 0.95 * (1.0 - smoothstep(0.2, 0.74, v))
			var turn := lerpf(gap, TAU - gap, u)
			var lift := maxf(v, 0.0) * PI * 0.5
			var n := Vector3(cos(turn) * cos(lift), sin(lift), sin(turn) * cos(lift))
			var bump := noise.get_noise_3dv(n * 1.5) * rough + noise.get_noise_3dv(n * 4.0) * rough * 0.3
			# Lits de neige tassée : des ressauts à peu près horizontaux, jamais réguliers.
			var bed := n.y * 9.0 + noise.get_noise_3dv(n * 2.0) * 2.0
			bump += beds * (smoothstep(0.0, 0.8, bed - floorf(bed)) - 0.5)
			var out := way(turn) * 2.5 * cos(lift) * (1.0 + bump)
			# Le dos, plus haut que l'avant : une congère poussée par le vent, pas une coupole.
			# Nul au sommet : tous les caps doivent s'y rejoindre à la même hauteur.
			var lean := 1.0 - 0.16 * cos(turn) * cos(lift)
			return out + Vector3.UP * (under(out) * (1.0 - v) - 0.25 + tall * pow(maxf(sin(lift), 0.0), 0.85) * (1.0 + bump * 0.7) * lean)
		var never := func(_u: float, _v: float) -> bool: return false
		add(shell(at, never, 132, 56, 0.34), material)
		for k in 10:
			var turn := 1.1 + k * (TAU - 2.2) / 9.0
			block(way(turn) * 2.15, 0.55)
		return at

	## Point de la peau, et sa normale vers le dehors.
	func _on_skin(at: Callable, u: float, v: float) -> Array:
		var here: Vector3 = at.call(u, v)
		var du: Vector3 = at.call(u + 0.004, v) - at.call(u - 0.004, v)
		var dv: Vector3 = at.call(u, v + 0.004) - at.call(u, minf(v, 0.99) - 0.004)
		var n := du.cross(dv).normalized()
		if n.dot(here - Vector3(0.0, 0.3, 0.0)) < 0.0:
			n = -n
		return [here, n.slerp(Vector3.UP, smoothstep(0.88, 0.99, v)) if v > 0.88 else n]

	## Neige tombée sur le dos de la voûte : elle en suit la forme et meurt en biseau.
	func cap(at: Callable, material: Material) -> void:
		var b := Shapes.Builder.new()
		var columns := 96
		var rows := 20
		for j in rows + 1:
			var t := float(j) / rows
			for i in columns + 1:
				var u := float(i) / columns
				var edge := 0.64 + 0.16 * noise.get_noise_2d(cos(u * TAU) * 16.0, sin(u * TAU) * 16.0)
				var v := lerpf(edge, 0.995, t)
				var skin := _on_skin(at, u, v)
				var thick := 0.01 + 0.13 * smoothstep(0.0, 0.3, t)
				b.point((skin[0] as Vector3) + (skin[1] as Vector3) * thick + Vector3.UP * thick * 0.5, skin[1], Vector2.ZERO)
		for j in rows:
			for i in columns:
				var a := j * (columns + 1) + i
				b.triangle(a, a + 1, a + columns + 1)
				b.triangle(a + 1, a + columns + 2, a + columns + 1)
		add(b.commit(ArrayMesh.new()), material)

	func ice() -> void:
		var glass := Matter.ice()
		# Le pied de la voûte : encoche bleue et saleté.
		glass.set_shader_parameter("foot", den.position.y)
		var snow := Matter.snow()
		var at := dome(glass, 0.2, 0.018, 2.35)
		cap(at, snow)
		var lumps: Array[ArrayMesh] = []
		for k in 4:
			lumps.append(Shapes.boulder(100 + k, 0.16, 6, 3))
		# Éboulis de glace appuyé contre le pied.
		for k in 44:
			var turn := rng.randf_range(1.15, TAU - 1.15)
			var big := rng.randf_range(0.14, 0.55)
			stone(lumps[k % 4], snow if k % 3 == 0 else glass, way(turn) * (rng.randf_range(2.45, 2.9) + big * 0.4), Vector3(big, big * 0.75, big), 0.35)
		# Stalactites sous l'arche : elles partent de la tranche, là où la voûte finit.
		var b := Shapes.Builder.new()
		for k in 46:
			var skin := _on_skin(at, 0.0 if k % 2 == 0 else 1.0, rng.randf_range(0.34, 0.70))
			var from: Vector3 = (skin[0] as Vector3) - (skin[1] as Vector3) * 0.17
			var long := minf(rng.randf_range(0.06, 0.5) * (1.0 if k % 5 else 1.5), from.y - under(from) - 0.95)
			if long < 0.05:
				continue
			var thick := 0.02 + long * 0.09
			from.y += 0.04
			Shapes.tube(b, PackedVector3Array([from, from + Vector3.DOWN * long * 0.4, from + Vector3.DOWN * long * 0.75, from + Vector3.DOWN * long]), PackedFloat32Array([thick, thick * 0.55, thick * 0.3, 0.002]), 8)
		add(b.commit(ArrayMesh.new()), glass)

	func salt() -> void:
		var crust := Matter.salt()
		var shape := dome(crust, 0.22, 0.015, 2.05)
		var clusters: Array[ArrayMesh] = []
		for k in 4:
			clusters.append(Matter.crystals(rng))
		for k in 46:
			var high := rng.randf()
			var skin := _on_skin(shape, rng.randf_range(0.06, 0.94), high * 0.85)
			var up: Vector3 = skin[1]
			var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			var size := rng.randf_range(0.10, 0.26) * (1.3 - high * 0.6)
			add(clusters[k % 4], crust, (skin[0] as Vector3) - up * size * 0.12, basis.scaled_local(Vector3.ONE * size))
		for k in 34:
			var turn := rng.randf_range(1.1, TAU - 1.1)
			var big := rng.randf_range(0.2, 0.6)
			stone(clusters[k % 4], crust, way(turn) * (rng.randf_range(2.5, 3.7) + big * 0.3), Vector3(big, big, big), 0.6, 0.05)

	## L'entrée d'une galerie : boisage pourri, planches, déblais entassés dessus, un bout de voie.
	func adit() -> void:
		var timber := skin(7, 1.8, 0.3, Vector3(1.25, 0.95, 0.68))
		var rock := skin(2, 0.55, 0.3, Vector3(1.25, 1.1, 1.0))
		var rust := iron(1.2, 0.0, 0.9)
		var b := Shapes.Builder.new()
		for frame in 4:
			var along := 1.8 - frame * 1.15
			var lean := rng.randfn() * 0.08
			var posts: Array[Vector3] = []
			for s: float in [-1.0, 1.0]:
				var foot := mouth * along + side * s * 1.55
				foot.y = under(foot) - 0.3
				var head := mouth * (along + lean) + side * s * 1.35 + Vector3.UP * (1.95 + rng.randfn() * 0.08)
				limb(b, [foot, head], 0.15, 0.14, 12, 0.3, 0.7)
				posts.append(head)
				block(mouth * along + side * s * 1.75, 0.45)
			limb(b, [posts[0] - side * 0.35 + Vector3.UP * 0.1, (posts[0] + posts[1]) * 0.5 + Vector3.UP * (0.06 - rng.randf() * 0.22), posts[1] + side * 0.35 + Vector3.UP * 0.12], 0.17, 0.16, 12, 0.3, 0.7)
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
		# Le talus qui a englouti la galerie : une masse pleine sur le boisage, sa bouche libre.
		var height_of := func(x: float, along: float) -> float:
			var high := 3.3 - x * x * 0.2 - pow(along + 1.4, 2.0) * 0.17
			high += 0.45 * noise.get_noise_2d(x * 2.5, along * 2.5) + 0.14 * absf(noise.get_noise_2d(x * 8.0, along * 8.0)) + 0.08 * noise.get_noise_2d(x * 23.0, along * 23.0)
			if absf(x) < 2.0 and along > -2.9:
				high = maxf(high, 2.42)
			return maxf(high, -0.3)
		var heap := func(x: float, along: float) -> Vector3:
			var spot := side * x + mouth * along
			var high: float = height_of.call(x, along)
			return spot + Vector3.UP * (under(spot) * clampf(1.0 - high / 2.4, 0.0, 1.0) + high)
		var mound := Shapes.Builder.new()
		var columns := 64
		var rows := 56
		for j in rows + 1:
			var along := lerpf(-5.2, 0.9, float(j) / rows)
			for i in columns + 1:
				var x := lerpf(-4.6, 4.6, float(i) / columns)
				var here: Vector3 = heap.call(x, along)
				var du: Vector3 = heap.call(x + 0.1, along) - heap.call(x - 0.1, along)
				var dv: Vector3 = heap.call(x, along + 0.1) - heap.call(x, along - 0.1)
				var n := du.cross(dv).normalized()
				mound.point(here, n if n.y > 0.0 else -n, Vector2.ZERO)
		for j in rows:
			for i in columns:
				var a := j * (columns + 1) + i
				mound.triangle(a, a + 1, a + columns + 1)
				mound.triangle(a + 1, a + columns + 2, a + columns + 1)
		# La face avant, de part et d'autre de la bouche ; au-dessus, seulement le front du toit.
		for i in columns:
			var x0 := lerpf(-4.6, 4.6, float(i) / columns)
			var x1 := lerpf(-4.6, 4.6, float(i + 1) / columns)
			var first := mound.vertices.size()
			for x: float in [x0, x1]:
				var top: Vector3 = heap.call(x, 0.9)
				var low := top
				low.y = 2.3 if absf(x) < 1.75 else under(top) - 0.3
				mound.point(top, mouth, Vector2.ZERO)
				mound.point(Vector3(low.x, minf(low.y, top.y), low.z), mouth, Vector2.ZERO)
			mound.triangle(first, first + 2, first + 1)
			mound.triangle(first + 2, first + 3, first + 1)
		# Fond et flancs vus de l'intérieur, entre les planches.
		for wall: Array in [
			[side * -1.8 + mouth * -2.9, side * 1.8 + mouth * -2.9, mouth],
			[side * -1.8 + mouth * -2.9, side * -1.8 + mouth * 0.9, side],
			[side * 1.8 + mouth * -2.9, side * 1.8 + mouth * 0.9, -side],
		]:
			var first := mound.vertices.size()
			for end: Vector3 in [wall[0], wall[1]]:
				mound.point(end + Vector3.UP * (under(end) - 0.3), wall[2], Vector2.ZERO, Color(0.25, 0.25, 0.25))
				mound.point(end + Vector3.UP * 2.4, wall[2], Vector2.ZERO, Color(0.25, 0.25, 0.25))
			mound.triangle(first, first + 2, first + 1)
			mound.triangle(first + 2, first + 3, first + 1)
		add(mound.commit(ArrayMesh.new()), rock)
		var lumps: Array[ArrayMesh] = []
		for k in 5:
			lumps.append(Shapes.boulder(800 + k, 0.18, 11, 3, true, 0.09))
		# Blocs à demi pris dans la masse, plus gros en bas.
		var set_: Array[Vector3] = []
		for k in 520:
			var x := rng.randf_range(-3.9, 3.9)
			var along := rng.randf_range(-4.6, 0.75)
			var high: float = height_of.call(x, along)
			if high < 0.0:
				continue
			var big := (0.12 + 0.42 * pow(rng.randf(), 2.0)) * (1.0 + 0.5 * clampf(1.0 - high / 2.4, 0.0, 1.0))
			# Rien qui déborde dans la bouche.
			if absf(x) < 1.7 + big and along > 0.9 - big * 1.2 and high < 2.7:
				continue
			var spot: Vector3 = heap.call(x, along)
			var crowded := false
			for other in set_:
				crowded = crowded or other.distance_to(spot) < big * 1.15
			if crowded:
				continue
			set_.append(spot)
			var basis := Basis.from_euler(Vector3(rng.randfn() * 0.5, rng.randf() * TAU, rng.randfn() * 0.5))
			add(lumps[k % lumps.size()], rock, spot - Vector3.UP * big * 0.3, basis.scaled_local(Vector3(big, big * 0.75, big)))
		for k in 10:
			var turn := 1.6 + k * (TAU - 3.2) / 9.0
			block(way(turn) * 2.3, 0.7)
		scree(rock, 1.0, 3.5, 40, 0.3)
		var rails := Shapes.Builder.new()
		for s: float in [-0.34, 0.34]:
			var line := []
			for k in 8:
				var spot := mouth * (1.0 + k * 0.5) + side * s * (1.0 + maxf(k - 4.0, 0.0) * 0.25)
				line.append(spot + Vector3.UP * (under(spot) + 0.04))
			var path := PackedVector3Array(line)
			var radii := PackedFloat32Array()
			radii.resize(path.size())
			radii.fill(0.045)
			Shapes.tube(rails, path, radii, 8, true)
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
		# Orgues : un pavage hexagonal, les fûts se touchent sans se traverser.
		var cell := 0.58
		var made := 0
		for j in range(-8, 9):
			for i in range(-8, 9):
				var along := (i + 0.5 * (j & 1)) * cell
				var across := j * cell * 0.866
				var far := Vector2(along, across).length()
				var turn := atan2(across, along)
				if far < 1.95 or far > 3.7 or absf(turn) < 0.66 or rng.randf() < smoothstep(2.9, 3.7, far) * 0.6:
					continue
				var high := maxf((4.2 - far) * rng.randf_range(0.7, 1.25), 0.25) * (1.0 + 0.5 * maxf(-cos(turn), 0.0))
				# Ceux du premier rang portent le toit.
				if far < 2.45 and absf(mouth.dot(way(turn)) * far + 0.3) < 1.8:
					high = 2.35
				made += 1
				var at := mouth * along + side * across
				var tall := high + 0.4
				var node := add(shafts[made % 4], basalt, at + Vector3.UP * (tall * 0.5 + under(at) - 0.4), Basis(Vector3.UP, rng.randf() * 0.1).scaled_local(Vector3(0.30, tall, 0.30)))
				# Les fûts du dehors, plus loin que la paroi du gîte.
				if far > 2.9:
					var foot: Vector3 = den.position + at + Vector3.UP * under(at)
					land._remains.obstacles.post(foot, foot + Vector3.UP * (tall - 0.4), 0.29, &"relief", node)
		for k in 7:
			var along := -2.1 + k * 0.55
			var lie := Basis(Quaternion(Vector3.UP, side.rotated(Vector3.UP, rng.randfn() * 0.05)))
			add(shafts[k % 4], basalt, mouth * along + side * rng.randfn() * 0.2 + Vector3.UP * (2.22 + rng.randfn() * 0.05), lie.scaled_local(Vector3(0.28, rng.randf_range(4.4, 5.0), 0.28)))
		# Fûts tombés, couchés le long de la butte.
		for k in 12:
			var turn := 0.9 + k * (TAU - 1.8) / 11.0
			var at := way(turn) * rng.randf_range(4.2, 4.9)
			var long := rng.randf_range(0.6, 1.3)
			var frame: Transform3D = land._remains.seat(den.place + Vector2(at.x, at.z), long * 0.5, 1.0)
			var lie := frame.basis * Basis(Quaternion(Vector3.UP, way(turn + PI * 0.5 + rng.randfn() * 0.15)))
			at.y = frame.origin.y - den.position.y + 0.14
			var node := add(shafts[k % 4], basalt, at, lie.scaled_local(Vector3(0.26, long, 0.26)))
			var run := lie.y * long * 0.5
			land._remains.obstacles.along(
				PackedVector3Array([den.position + at - run, den.position + at + run]),
				PackedFloat32Array([0.25, 0.25]), &"relief", node
			)
		for k in 10:
			var turn := 1.0 + k * (TAU - 2.0) / 9.0
			block(way(turn) * 2.3, 0.6)
		scree(basalt, 0.9, 3.7, 34, 0.26)

	## Une coque de métal retournée : tôles rongées, membrures, proue ouverte vers l'eau.
	func wreck() -> void:
		var rust := iron(0.9, 0.45, 0.65)
		var dark := iron(1.4, 0.2, 0.9)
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
				radii.append(0.085 * (1.0 + 0.7 * noise.get_noise_2d(k * 1.9, rib * 7.0)))
			Shapes.gnarl(b, path, radii, 12, noise, 0.3, 0.85)
		var keel := PackedVector3Array()
		var keel_radii := PackedFloat32Array()
		for k in 17:
			keel.append(at.call(0.5, k / 16.0) + Vector3.UP * 0.05)
			keel_radii.append(0.10)
		keel.append(keel[-1] + mouth * 0.7 + Vector3.UP * 0.1)
		keel_radii.append(0.03)
		Shapes.gnarl(b, keel, keel_radii, 14, noise, 0.3, 0.8)
		limb(b, [side * 2.3 + mouth * 1.4 + Vector3.UP * (under(side * 2.3 + mouth * 1.4) - 0.2), side * 2.6 + mouth * 2.4 + Vector3.UP * 0.9, side * 2.0 + mouth * 3.6 + Vector3.UP * (under(side * 2.0 + mouth * 3.6) - 0.1)], 0.08, 0.06, 12, 0.35, 0.8)
		wood(b, dark)
		for k in 6:
			var spot := side * (-1.0 if k % 2 else 1.0) * rng.randf_range(2.3, 3.4) + mouth * rng.randf_range(-2.0, 2.6)
			var wide := rng.randf_range(0.3, 0.8)
			lay(Shapes.floe(300 + k, 0.04), rust, spot, Vector3(wide, 1.0, wide * 0.7))
		scree(dark, 1.2, 2.5, 26, 0.22)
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
		var rust := iron(0.7, 0.1, 0.45)
		var dark := iron(1.4, 0.0, 0.9)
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
				radii.append(0.10 * (1.0 + 0.5 * noise.get_noise_2d(k * 1.7, ring * 40.0)))
			Shapes.gnarl(b, path, radii, 12, noise, 0.25, 0.9)
		# Fond bombé à l'arrière.
		for k in 9:
			var deep := 1.0 - k / 9.0
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for s in 49:
				var turn := s / 48.0 * TAU
				path.append(-mouth * (3.45 + 0.4 * (1.0 - deep * deep)) + (side * sin(turn) + Vector3.UP * cos(turn)) * 1.8 * deep + Vector3.UP * 0.85)
				radii.append(0.14 * (1.0 + 0.2 * noise.get_noise_2d(s * 1.3, k * 9.0)))
			Shapes.gnarl(b, path, radii, 10, noise, 0.2, 0.5)
		limb(b, [mouth * -2.0 + Vector3.UP * 2.7, mouth * -2.0 + Vector3.UP * 3.4, mouth * -0.9 + Vector3.UP * 3.5, side * 3.0 + Vector3.UP * (under(side * 3.0) - 0.2)], 0.17, 0.17, 14, 0.35)
		wood(b, dark)
		for k in 8:
			var spot := side * (-1.0 if k % 2 else 1.0) * rng.randf_range(1.9, 3.0) + mouth * rng.randf_range(-3.0, 2.8)
			var wide := rng.randf_range(0.4, 1.0)
			lay(Shapes.floe(330 + k, 0.06), skin(5, 1.4, 0.0, Vector3(0.10, 0.08, 0.06)), spot, Vector3(wide, 1.0, wide * 0.6))
		for k in 7:
			var along := -3.0 + k * 0.75
			for s: float in [-1.0, 1.0]:
				block(mouth * along + side * s * 1.75, 0.4)
		block(-mouth * 3.5, 1.0)

	## Des pans de béton tombés les uns contre les autres.
	func ruin() -> void:
		var concrete := skin(2, 0.5, 0.35, Vector3(0.75, 0.78, 0.72))
		var slab: ArrayMesh = land._remains.pieces[0]
		var wall: ArrayMesh = land._remains.pieces[2]
		var walls: ShaderMaterial = land._remains._concrete[2]
		# Les deux pans montent vers l'arrière : la dalle s'y couche, penchée de même.
		for panel: Array in [
			[side * 1.9, mouth, 1.0, -0.04],
			[-side * 1.9, mouth, 1.0, 0.04],
			[-mouth * 2.25, side, 0.85, 0.0],
		]:
			var at: Vector3 = panel[0]
			var run: Vector3 = panel[1]
			var size: float = panel[2]
			var basis := Basis(run, Vector3.UP, run.cross(Vector3.UP)) * Basis(Vector3.RIGHT, float(panel[3]))
			add(wall, walls, at + Vector3.UP * (under(at) + 1.5 * size - 0.25), basis.scaled_local(Vector3.ONE * size))
		var level := under(Vector3.ZERO) * 0.5 + 1.96
		add(slab, land._remains._concrete[0], Vector3.UP * level - mouth * 0.2, Basis(mouth, Vector3.UP, mouth.cross(Vector3.UP)).rotated(side, 0.2 * signf(side.cross(mouth).y)))
		var lumps: Array[ArrayMesh] = land._remains.rocks
		for k in 40:
			var turn := rng.randf_range(1.1, TAU - 1.1)
			var big := rng.randf_range(0.15, 0.5)
			stone(lumps[k % 4], concrete, way(turn) * (rng.randf_range(2.4, 3.8) + big * 0.4), Vector3(big, big * 0.7, big), 0.4)
		var b := Shapes.Builder.new()
		for k in 18:
			var from := Vector3.UP * (level - 0.33) + side * rng.randf_range(-1.3, 1.3) + mouth * 1.2
			limb(b, [from, from + mouth * 0.25 + Vector3.DOWN * 0.1, from + mouth * 0.32 + Vector3(rng.randfn() * 0.1, -rng.randf_range(0.2, 0.55), 0.0)], 0.022, 0.012, 5)
		wood(b, iron(1.0, 0.0, 1.0))
		for k in 10:
			var turn := 1.0 + k * (TAU - 2.0) / 9.0
			block(way(turn) * 2.2, 0.55)
