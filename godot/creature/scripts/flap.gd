extends RefCounted
## Le morceau arraché qui part avec la gueule (spec 054, règle 20) : une longue lanière, cuir et poil d'un côté, chair de
## l'autre, le bout en charpie. Le maillage seul ; `wounds.gd` (`morsel`) l'habille de la peau d'où il vient.
##
## Il pend de l'origine vers -Y, le cuir vers +Z. UV : autour (cuir de 0 à 0,5), puis de la gueule (0) au bout libre (1).
## UV2 : ce que c'est (`SLAB`, `THREAD`, `HAIR`), dos-ventre. CUSTOM0 : la place au repos sur la peau, et son motif.

const SLAB := 0.0
const THREAD := 1.0
const HAIR := 2.0

const AROUND := 16
const ALONG := 48
const THREADS := 9
const HAIRS := 900
## Places de la peau gardées, au plus, pour y lire le motif.
const PLACES := 260


## La peau sous une bouchée : où, et son motif. `bite` : `at`, `ahead`, `long`, `tear`, `wide`.
class Hide:
	var at := Vector3.ZERO
	var ahead := Vector3.FORWARD
	var across := Vector3.RIGHT
	var back := 0.1
	var places := PackedVector3Array()
	var coat := PackedVector2Array()

	func read(mesh: Dictionary, bite: Dictionary) -> void:
		var away: Vector3 = bite["away"]
		ahead = bite["ahead"]
		across = away.cross(ahead)
		var long: float = bite["long"]
		var tear: float = bite["tear"]
		at = bite["at"] + ahead * long * 0.8
		back = long * 1.8 + tear
		var middle := at - ahead * back * 0.5
		var reach: float = back * 0.5 + bite["wide"]
		var points: PackedVector3Array = mesh["vertices"]
		var marks: PackedFloat32Array = mesh["coat"]
		var found := PackedInt32Array()
		for i: int in mesh.get("web_from", points.size()):
			if points[i].distance_squared_to(middle) < reach * reach:
				# Cette bande de peau seule : ni l'autre flanc, ni les côtés, sinon il ne reste que quelques points dessous.
				var off := points[i] - at
				if absf(off.dot(across)) < bite["wide"] * 1.3 and off.dot(away) > -0.12 - back * 0.25:
					found.append(i)
		var leap := maxi(ceili(found.size() / float(PLACES)), 1)
		for k in range(0, found.size(), leap):
			places.append(points[found[k]])
			coat.append(Vector2(marks[found[k] * 4], marks[found[k] * 4 + 1]))

	## La place au repos de ce point du morceau, et (motif, dos-ventre) là.
	func near(side: float, along: float, half: float) -> Array:
		var p := at + across * side * half - ahead * along * back
		var best := Vector2(0.5, 0.5)
		var least := INF
		for i in places.size():
			var gap := places[i].distance_squared_to(p)
			if gap < least:
				least = gap
				best = coat[i]
		return [p, best]


## `span` : largeur et longueur, en mètres. `number` : deux morceaux de la même bête ne se ressemblent pas.
static func strip(span: Vector2, number: int, hide: Hide = null) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = 0.1
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	var made := Sheet.new()
	var row := AROUND + 1
	var spots := PackedVector3Array()
	for j in ALONG + 1:
		var v := j / float(ALONG)
		# À peine pincée par les dents, puis de largeur inégale : chaque bord a cédé pour son compte.
		var girth := lerpf(0.72, 1.0, smoothstep(0.0, 0.25, v)) * (1.0 - 0.30 * smoothstep(0.45, 1.0, v))
		girth *= sqrt(1.0 - 0.90 * pow(smoothstep(0.86, 1.0, v), 2.0))
		var left := clampf(1.0 + 1.2 * noise.get_noise_2d(v * 17.0, 40.0) + 0.25 * noise.get_noise_2d(v * 36.0, 80.0), 0.35, 1.5)
		var right := clampf(1.0 + 1.2 * noise.get_noise_2d(v * 17.0, 240.0) + 0.25 * noise.get_noise_2d(v * 36.0, 280.0), 0.35, 1.5)
		var middle := span.x * 0.45 * noise.get_noise_2d(v * 14.0, 140.0) * smoothstep(0.0, 0.3, v)
		# Pincé à plat entre les dents, puis charnu.
		var thick := span.x * 0.17 * girth * lerpf(0.10, 1.0, smoothstep(0.0, 0.10, v)) * (1.0 + 0.5 * noise.get_noise_2d(v * 20.0, 90.0))
		for i in row:
			var angle := TAU * i / AROUND
			var side := cos(angle)
			var half := span.x * 0.5 * girth * lerpf(left, right, side * 0.5 + 0.5)
			var lump := 1.0 + 0.5 * noise.get_noise_2d(side * 8.0 + 300.0, v * 30.0)
			var deep := sin(angle) * thick * (0.40 if i <= AROUND / 2.0 else 1.5 * lump)
			deep -= 0.30 * half * side * side # le cuir se recroqueville vers la chair
			# Le bout : coupé de biais, en langues de longueurs inégales.
			var short := (0.16 * (side * 0.5 + 0.5) + 0.9 * absf(noise.get_noise_2d(side * 18.0 + 500.0, 7.0))) * smoothstep(0.45, 1.0, v)
			spots.append(_hang(Vector3(middle + side * half, 0.0, deep), v * (1.0 - minf(short, 0.5)), span))
	for j in ALONG + 1:
		for i in row:
			var k := j * row + i
			var turn := i % AROUND
			var round_by := spots[j * row + (turn + 1) % AROUND] - spots[j * row + (turn + AROUND - 1) % AROUND]
			var down := spots[mini(j + 1, ALONG) * row + i] - spots[maxi(j - 1, 0) * row + i]
			var out := round_by.cross(down).normalized()
			made.add(spots[k], out, Vector2(i / float(AROUND), j / float(ALONG)), SLAB, hide, cos(TAU * i / AROUND), span.x * 0.5)
	# Le dehors dans le sens des aiguilles d'une montre : à l'envers, Godot retourne la normale et le cuir est noir au soleil.
	for j in ALONG:
		for i in AROUND:
			var a := j * row + i
			made.index.append_array([a, a + row, a + 1, a + 1, a + row, a + row + 1])
	# La charpie : des fils de viande et de tendon, au bout surtout.
	for n in THREADS:
		var v := lerpf(0.62, 0.97, sqrt(dice.randf()))
		var i := dice.randi() % AROUND
		var from := spots[roundi(v * ALONG) * row + i]
		var long := span.y * dice.randf_range(0.07, 0.24)
		var sway := Vector3(dice.randf_range(-0.3, 0.3), -1.0, dice.randf_range(-0.3, 0.3))
		var fat := span.x * dice.randf_range(0.012, 0.035)
		var first := made.points.size()
		for s in 5:
			var t := s / 4.0
			var spot := from + Vector3(sway.x * t * (1.0 - 0.5 * t), sway.y * t, sway.z * t * (1.0 - 0.5 * t)) * long + Vector3.UP * fat * 2.0
			for c in 4:
				var out := Vector3(cos(c * TAU / 3.0), 0.0, sin(c * TAU / 3.0))
				made.add(spot + out * fat * (1.0 - 0.85 * t), out, Vector2(0.75 + 0.05 * c, v + n), THREAD, null, 0.0, 0.0)
		for s in 4:
			for c in 3:
				var a := first + s * 4 + c
				made.index.append_array([a, a + 4, a + 1, a + 1, a + 4, a + 5])
	# Le poil : couché sur le cuir, et qui dépasse des bords.
	for n in HAIRS:
		var v := dice.randf_range(0.02, 0.84)
		var at_rim := dice.randf() < 0.45
		var turn := (dice.randf_range(-0.02, 0.05) if at_rim else dice.randf_range(0.03, 0.25)) * AROUND
		if dice.randf() < 0.5:
			turn = AROUND * 0.5 - turn
		var j := clampi(floori(v * ALONG), 0, ALONG - 1)
		var i := posmod(floori(turn), AROUND)
		var on := spots[j * row + i].lerp(spots[j * row + i + 1], turn - floorf(turn)).lerp(spots[(j + 1) * row + i], v * ALONG - j)
		var out := made.normals[j * row + i]
		var fall := (Vector3.DOWN + out * 0.30 + Vector3(dice.randf_range(-0.3, 0.3), 0, 0)).normalized()
		var wide := fall.cross(out).normalized() * span.x * dice.randf_range(0.005, 0.010)
		var long := span.x * dice.randf_range(0.10, 0.24)
		var first := made.points.size()
		var side := cos(TAU * turn / AROUND)
		for corner: Array in [[-wide, 0.0], [wide, 0.0], [fall * long, 1.0]]:
			made.add(on + corner[0], out, Vector2(corner[1], v), HAIR, hide, side, span.x * 0.5)
		made.index.append_array([first, first + 2, first + 1])
	return made.commit()


## Il pend un peu courbe, et se vrille de plus d'un quart de tour : on voit le cuir, puis la chair.
static func _hang(p: Vector3, v: float, span: Vector2) -> Vector3:
	return p.rotated(Vector3.UP, 1.9 * smoothstep(0.15, 1.0, v)) + Vector3(0.07 * sin(v * 2.6) * span.y, -v * span.y, 0.05 * v * v * span.y)


class Sheet:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom := PackedFloat32Array()
	var index := PackedInt32Array()

	func add(p: Vector3, n: Vector3, at: Vector2, kind: float, hide: Hide, side: float, half: float) -> void:
		points.append(p)
		normals.append(n)
		uv.append(at)
		var place := Vector3.ZERO
		var coat := Vector2(0.0, 0.6)
		if hide != null:
			var found := hide.near(side, at.y, half)
			place = found[0]
			coat = found[1]
		uv2.append(Vector2(kind, coat.y))
		custom.append_array([place.x, place.y, place.z, coat.x])

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		arrays[Mesh.ARRAY_INDEX] = index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		)
		return mesh
