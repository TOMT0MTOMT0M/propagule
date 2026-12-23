extends Node3D
## Les mottes à tubercule, à l'écran : terre soulevée coiffée d'une rosette en fleur,
## la terre qui gicle pendant qu'on creuse, le tubercule qui sort. La règle dit tout
## (`ShoreSim.dug`, `digging`) :
## ici on affiche.

## Jusqu'où la terre qui gicle se rattache à une motte (m).
const Shapes := preload("res://landscape/shapes.gd")
const PlantShader := preload("res://shore/shore_mound_plant.gdshader")

const REACH := 2.5
const TUBER_SECONDS := 1.8
## Garde-fou : il ne reste pas à la bouche plus longtemps (s).
const CARRY_MOST := 14.0
const EARTH := Color(0.17, 0.11, 0.07)
const SOIL := Color(0.34, 0.27, 0.20)
const SOIL_DAMP := Color(0.21, 0.165, 0.12)
const LEAF := Color(0.22, 0.43, 0.15)
const LEAF_YELLOW := Color(0.58, 0.51, 0.22)
const FLOWER := Color(0.76, 0.60, 0.82)

var places := PackedVector2Array()
## Mottes creusées aujourd'hui, d'après la règle.
var done := PackedInt32Array()
## Le tubercule reste sorti tant que la bouche ne l'a pas pris.
var held := false

var _shore: Node
var _heaps: MultiMesh
var _tufts: MultiMesh
## Trous creusés, un maillage par motte, posé sur le relief.
var _holes := {}
var _dirt := CPUParticles3D.new()
var _tuber := MeshInstance3D.new()
var _busy := -1
var _out := 0.0
var _base := 0.0
var _thud := 0.0
## Dans la bouche : part qui reste (1 entier) et secondes depuis la prise.
var _left := 1.0
var _carried := -1.0


func _init(shore: Node) -> void:
	_shore = shore
	_heaps = _many(_heap_mesh())
	_tufts = _many(_tuft_mesh())
	var clod := SphereMesh.new()
	clod.radius = 0.03
	clod.height = 0.06
	clod.radial_segments = 5
	clod.rings = 3
	clod.material = _matte(EARTH)
	_dirt.mesh = clod
	_dirt.emitting = false
	_dirt.amount = 24
	_dirt.lifetime = 0.6
	_dirt.direction = Vector3.UP
	_dirt.spread = 55.0
	_dirt.initial_velocity_min = 1.0
	_dirt.initial_velocity_max = 2.4
	_dirt.gravity = Vector3.DOWN * 9.8
	_dirt.scale_amount_min = 0.5
	_dirt.scale_amount_max = 1.4
	add_child(_dirt)
	_tuber.mesh = _tuber_mesh()
	_tuber.hide()
	add_child(_tuber)


## Une journée s'ouvre, ou reprend : les mottes à leur place, celles déjà creusées aplaties.
func morning(spots: PackedVector2Array) -> void:
	places = spots
	_busy = -1
	_out = 0.0
	gone()
	_dirt.emitting = false
	done = _shore._sim.dug()
	for hole: Node in _holes.values():
		hole.queue_free()
	_holes.clear()
	for many: MultiMesh in [_heaps, _tufts]:
		many.instance_count = places.size()
	for i in places.size():
		_put(i, 0.0)
	print("SHORE: mounds %d" % places.size())


## La motte encore pleine la plus proche ; `at` s'il n'y en a plus.
func nearest(at: Vector2) -> Vector2:
	var rank := _nearest(at, INF)
	return places[rank] if rank >= 0 else at


## Le tubercule sorti et encore à terre ; `INF` : aucun.
func tuber() -> Vector3:
	return _tuber.position if _tuber.visible and _carried < 0.0 else Vector3.INF


## La bouche l'a pris : il la suit.
func bitten() -> void:
	held = false
	_out = 0.0
	_left = 1.0
	_carried = 0.0
	_dirt.emitting = false


## Une mastication : il en reste `left`, de 0 à 1.
func chewed(left: float) -> void:
	_left = clampf(left, 0.0, 1.0)


## Avalé, ou abandonné.
func gone() -> void:
	held = false
	_carried = -1.0
	_tuber.hide()


## L'événement « creusé » : le trou reste, le tubercule sort.
func dug_now() -> void:
	var before := done
	done = _shore._sim.dug()
	for i in done:
		if not before.has(i):
			_put(i, 0.0)
			_tuber.position = _ground(places[i])
			_base = _tuber.position.y
			_tuber.show()
			_shore._ambience.unearth(_shore.player.motor.mass)
			_shore._contact.note(&"unearth", _shore._time)
			_out = TUBER_SECONDS
			_dirt.position = _tuber.position
			_dirt.restart()
			print("SHORE: dug %d" % i)


func _process(delta: float) -> void:
	if _carried >= 0.0:
		_carry(delta)
	elif _out > 0.0:
		_rise(delta)
	if _shore.now.is_empty() or places.is_empty():
		return
	var part: float = _shore.now.get("digging", 0.0)
	var at: Vector2 = _shore.player.motor.position
	var active: bool = part > 0.0 and _shore._acting() and _shore.now.get("target", 0) == 4
	if active and _busy < 0:
		_busy = _nearest(at, REACH)
	if _busy < 0:
		return
	if done.has(_busy):
		_busy = -1
		return
	_put(_busy, part)
	if _out <= 0.0:
		_dirt.position = _ground(places[_busy])
		_dirt.emitting = active
	if active:
		_thud -= delta
		if _thud <= 0.0:
			_thud = 0.35
			_shore._ambience.dig(0.4 + 0.6 * part, _shore.player.motor.mass)
			_shore._contact.note(&"dig", 0.4 + 0.6 * part)
	elif part <= 0.0:
		_busy = -1


## En travers de la gueule, plus court à chaque mastication.
func _carry(delta: float) -> void:
	_carried += delta
	var player: Node3D = _shore.player
	if _carried > CARRY_MOST:
		gone()
		return
	var ahead: Vector2 = player.motor.forward()
	var forward := Vector3(ahead.x, 0.0, ahead.y)
	var side := Vector3.UP.cross(forward).normalized()
	var size: float = clampf(player.plan.hip_height / 0.5, 0.65, 1.3)
	var long := lerpf(0.3, 1.0, _left)
	var thick := lerpf(0.65, 1.0, _left)
	var turn := Basis(forward, side, forward.cross(side))
	_tuber.transform = Transform3D(
		turn.scaled_local(Vector3(thick, long, thick) * size),
		player.rig.mouth_at - forward * 0.015 * size
	)


## Il se dégage de la terre, couché dans son trou, puis il est mangé.
func _rise(delta: float) -> void:
	_out -= delta
	if held:
		_out = maxf(_out, TUBER_SECONDS * 0.4)
	var t := 1.0 - _out / TUBER_SECONDS
	var up := sin(minf(t * 2.0, 1.0) * PI * 0.5)
	_tuber.position.y = _base - 0.08 + 0.27 * up
	_tuber.rotation = Vector3(1.25 + 0.12 * sin(t * 26.0) * (1.0 - t), 0.6, 0.0)
	_tuber.scale = Vector3.ONE * (1.0 - smoothstep(0.75, 1.0, t))
	if _out <= 0.0:
		_tuber.hide()
		_dirt.emitting = false


func _nearest(at: Vector2, reach: float) -> int:
	var best := -1
	var gap := reach
	for i in places.size():
		if not done.has(i) and at.distance_to(places[i]) < gap:
			gap = at.distance_to(places[i])
			best = i
	return best


## `part` : avancement du trou, de 0 à 1. Une motte creusée devient un cratère, sans plante.
func _put(i: int, part: float) -> void:
	var empty := done.has(i)
	var at := _ground(places[i])
	var up := _slope(places[i])
	var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, i * 2.4)
	var heap := Vector3.ZERO if empty else Vector3(1.0, 1.0 - 0.6 * part, 1.0)
	_heaps.set_instance_transform(i, Transform3D(turn.scaled_local(heap), at))
	if empty and not _holes.has(i):
		var hole := MeshInstance3D.new()
		hole.mesh = _crater_mesh(i)
		hole.position = at
		add_child(hole)
		_holes[i] = hole
	var tuft := 0.0 if empty else (1.0 - 0.35 * part) * (0.92 + 0.04 * (i % 5))
	var lean := Basis(Vector3.UP, i * 2.4) * Basis(Vector3.RIGHT, sin(part * 40.0) * 0.3 * part)
	var top := at + up * 0.14 * heap.y
	_tufts.set_instance_transform(i, Transform3D(lean.scaled_local(Vector3.ONE * tuft), top))


## La normale du sol sous la motte, pour qu'elle épouse la pente.
func _slope(at: Vector2) -> Vector3:
	var ground: Node3D = _shore.land.ground
	var dx: float = ground.height(at.x + 0.3, at.y) - ground.height(at.x - 0.3, at.y)
	var dz: float = ground.height(at.x, at.y + 0.3) - ground.height(at.x, at.y - 0.3)
	return Vector3(-dx, 0.6, -dz).normalized()


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _shore.land.ground.height(at.x, at.y), at.y)


func _many(mesh: Mesh) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	add_child(node)
	return many


static func _matte(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.95
	return material


## Un dôme de terre grumeleuse d'un demi-mètre, et ses mottes autour.
static func _heap_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var b := Shapes.Builder.new()
	var shape := func(t: float, turn: float) -> Vector3:
		var lumps := sin(turn * 3.0 + t * 5.0) + 0.6 * sin(turn * 7.0 - t * 11.0)
		var r := t * 0.44 * (1.0 + 0.11 * lumps * t)
		var y := 0.18 * pow(maxf(cos(t * PI * 0.5), 0.0), 1.3) * (1.0 + 0.10 * lumps) - 0.025 * t
		return Vector3(cos(turn) * r, y, sin(turn) * r)
	_surface(b, shape, 7, 26, func(t: float) -> Color: return SOIL.lerp(SOIL_DAMP, t * 0.7))
	var ball := _ball()
	for k in 90:
		var turn := rng.randf() * TAU
		var t := rng.randf_range(0.25, 1.05)
		var size := 0.008 + 0.03 * pow(rng.randf(), 3.0)
		var at: Vector3 = shape.call(minf(t, 1.0), turn)
		if t > 0.9:
			at = Vector3(cos(turn), 0.0, sin(turn)) * t * 0.47
		_clod(b, ball, rng, at + Vector3.UP * size * 0.3, size, SOIL.lerp(SOIL_DAMP, rng.randf()))
	return _soil(b)


## Le trou : un bourrelet de terre meuble, le fond sombre et humide, les déblais rejetés d'un côté
## et des mottes de toutes tailles, beaucoup de petites et peu de grosses. Chaque sommet suit le
## sol sous lui.
func _crater_mesh(i: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 97 + i * 131
	var noise := FastNoiseLite.new()
	noise.seed = rng.seed
	noise.frequency = 9.0
	noise.fractal_octaves = 4
	var ground: Node3D = _shore.land.ground
	var centre := _ground(places[i])
	var toward := i * 2.4
	var lay := func(spot: Vector3) -> Vector3:
		spot.y += ground.height(centre.x + spot.x, centre.z + spot.z) - centre.y
		return spot
	var height := func(x: float, z: float) -> float:
		var far := Vector2(x, z).length()
		var side := cos(atan2(z, x) - toward)
		var lip := 0.055 * exp(-pow((far - 0.27) / 0.11, 2.0)) * (1.0 + 0.4 * side)
		var spoil := 0.065 * exp(-pow((far - 0.37) / 0.15, 2.0)) * pow(maxf(side, 0.0), 2.0)
		var rough := noise.get_noise_2d(x, z) * 0.028 * smoothstep(0.62, 0.25, far)
		return maxf(0.012 + lip + spoil + rough, 0.006) - 0.02 * smoothstep(0.45, 0.62, far)
	var shape := func(t: float, turn: float) -> Vector3:
		var edge := 1.0 + 0.25 * noise.get_noise_2d(cos(turn) * 0.6, sin(turn) * 0.6)
		var r := t * 0.6 * edge
		var x := cos(turn) * r
		var z := sin(turn) * r
		return lay.call(Vector3(x, height.call(x, z), z))
	var tone := func(t: float) -> Color:
		return SOIL_DAMP.darkened(0.55).lerp(SOIL_DAMP.lerp(SOIL, 0.5), smoothstep(0.12, 0.5, t))
	var b := Shapes.Builder.new()
	_surface(b, shape, 24, 64, tone)
	var ball := _ball()
	for k in 320:
		var thrown := k % 3 != 0
		var turn := toward + rng.randfn(0.0, 0.6) if thrown else rng.randf() * TAU
		var far := absf(rng.randfn(0.36, 0.13)) if thrown else rng.randf_range(0.1, 0.55)
		var size := 0.006 + 0.028 * pow(rng.randf(), 4.0)
		var x := cos(turn) * far
		var z := sin(turn) * far
		var rest: float = height.call(x, z) if far < 0.6 else 0.0
		var at: Vector3 = lay.call(Vector3(x, maxf(rest, 0.0) + size * 0.15, z))
		var shade := SOIL.lerp(SOIL_DAMP, rng.randf())
		_clod(b, ball, rng, at, size, shade)
	return _soil(b)


## Une nappe de révolution : `shape(t, angle)`, t de 0 (centre) à 1 (bord, sous le sol).
static func _surface(
	b: Shapes.Builder, shape: Callable, rings: int, sectors: int, tone: Callable
) -> void:
	var first := b.vertices.size()
	for ring in rings + 1:
		var t := float(ring) / rings
		for k in sectors:
			var turn := TAU * k / sectors
			var at: Vector3 = shape.call(t, turn)
			var out: Vector3 = shape.call(minf(t + 0.02, 1.0), turn)
			out -= shape.call(maxf(t - 0.02, 0.0), turn)
			var girth: Vector3 = shape.call(maxf(t, 0.05), turn + 0.05)
			girth -= shape.call(maxf(t, 0.05), turn - 0.05)
			var normal := girth.cross(out).normalized()
			b.point(at, normal if normal.y > 0.0 else -normal, Vector2(t, 0.0), tone.call(t))
	for ring in rings:
		for k in sectors:
			var a := first + ring * sectors + k
			var c := first + ring * sectors + (k + 1) % sectors
			b.triangle(a, a + sectors, c + sectors)
			if ring > 0:
				b.triangle(a, c + sectors, c)


## Une boule de 42 points (icosaèdre subdivisé une fois) : [points, indices].
static func _ball() -> Array:
	var g := (1.0 + sqrt(5.0)) * 0.5
	var points: Array[Vector3] = []
	for a: float in [-1.0, 1.0]:
		for b: float in [-g, g]:
			points.append(Vector3(a, b, 0.0).normalized())
			points.append(Vector3(0.0, a, b).normalized())
			points.append(Vector3(b, 0.0, a).normalized())
	var edge := 2.0 / sqrt(1.0 + g * g) * 1.1
	var faces := PackedInt32Array()
	var halves := {}
	var half := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not halves.has(key):
			halves[key] = points.size()
			points.append((points[a] + points[b]).normalized())
		return halves[key]
	for i in 12:
		for j in range(i + 1, 12):
			for k in range(j + 1, 12):
				if (
					points[i].distance_to(points[j]) > edge
					or points[j].distance_to(points[k]) > edge
					or points[i].distance_to(points[k]) > edge
				):
					continue
				var ij: int = half.call(i, j)
				var jk: int = half.call(j, k)
				var ik: int = half.call(i, k)
				faces.append_array([i, ij, ik, j, jk, ij, k, ik, jk, ij, jk, ik])
	return [points, faces]


## Une motte : une boule cabossée et un peu aplatie, aux normales lisses.
static func _clod(
	b: Shapes.Builder,
	ball: Array,
	rng: RandomNumberGenerator,
	at: Vector3,
	size: float,
	tone: Color
) -> void:
	var axle := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5)
	var spin := Basis(axle.normalized(), rng.randf() * TAU)
	var flat := Vector3(rng.randf_range(0.85, 1.3), rng.randf_range(0.55, 0.85), 1.0)
	var phase := Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
	var first := b.vertices.size()
	for point: Vector3 in ball[0]:
		var bump := 0.22 * sin(point.x * 2.7 + phase.x) * sin(point.y * 3.1 + phase.y)
		bump += 0.16 * sin(point.z * 4.3 + phase.z) + rng.randf_range(-0.07, 0.07)
		var out: Vector3 = spin * point
		b.point(
			at + out * size * (1.0 + bump) * flat, (out / flat).normalized(), Vector2.ZERO, tone
		)
	var faces: PackedInt32Array = ball[1]
	for f in range(0, faces.size(), 3):
		b.triangle(first + faces[f], first + faces[f + 1], first + faces[f + 2])


static func _soil(b: Shapes.Builder) -> ArrayMesh:
	var mesh := b.commit(ArrayMesh.new())
	var material := _matte(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.metallic_specular = 0.15
	# Le grain : des miettes d'un à deux centimètres, en relief et en teinte.
	var grain := FastNoiseLite.new()
	grain.seed = 7
	grain.frequency = 0.045
	grain.fractal_octaves = 4
	var relief := NoiseTexture2D.new()
	relief.noise = grain
	relief.seamless = true
	relief.as_normal_map = true
	relief.bump_strength = 9.0
	relief.generate_mipmaps = true
	var shades := Gradient.new()
	shades.set_color(0, Color(0.45, 0.43, 0.42))
	shades.set_color(1, Color(1.3, 1.25, 1.2))
	var speckle := NoiseTexture2D.new()
	speckle.noise = grain
	speckle.seamless = true
	speckle.color_ramp = shades
	material.albedo_texture = speckle
	material.normal_enabled = true
	material.normal_texture = relief
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 2.6
	mesh.surface_set_material(0, material)
	return mesh


## La plante : une rosette de feuilles arquées, deux hampes fines et leurs ombelles.
static func _tuft_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var b := Shapes.Builder.new()
	# Grandes feuilles étalées dehors, jeunes feuilles dressées au cœur ; deux vieilles jaunies.
	for k in 15:
		var inner := k / 14.0
		var turn := k * 2.39996 + rng.randf_range(-0.2, 0.2)
		var length := lerpf(0.56, 0.30, inner) * rng.randf_range(0.85, 1.15)
		var rise := lerpf(0.90, 1.45, inner) + rng.randf_range(-0.12, 0.12)
		var tone := LEAF.darkened(rng.randf_range(0.0, 0.22))
		tone = tone.lerp(Color(0.40, 0.60, 0.21), inner * 0.6)
		if k == 1 or k == 4:
			tone = LEAF_YELLOW.darkened(rng.randf_range(0.0, 0.15))
			rise -= 0.3
			length *= 0.72
		_leaf(b, turn, rise, length, length * rng.randf_range(0.13, 0.17), tone)
	_scape(b, rng, 0.6, 0.76, 0.13)
	_scape(b, rng, 3.5, 0.60, 0.17)
	b.sides_.resize(b.vertices.size())
	var mesh := b.commit(ArrayMesh.new())
	var material := ShaderMaterial.new()
	material.shader = PlantShader
	mesh.surface_set_material(0, material)
	return mesh


## Une feuille pliée sur sa nervure, effilée, qui part à `rise` radians et retombe.
static func _leaf(
	b: Shapes.Builder, turn: float, rise: float, length: float, half: float, tone: Color
) -> void:
	const PARTS := 9
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var side := Vector3(-out.z, 0.0, out.x)
	var at := out * 0.02
	var first := b.vertices.size()
	for s in PARTS + 1:
		var t := float(s) / PARTS
		var angle := rise - 1.9 * t * t
		var forward := out * cos(angle) + Vector3.UP * sin(angle)
		var up := forward.cross(side).normalized()
		if up.y < 0.0 and angle > -PI * 0.5:
			up = -up
		# Pétiole étroit, limbe large au milieu, pointe effilée ; bord légèrement ondulé.
		var wide := half * (0.14 + 0.86 * pow(sin(PI * pow(t, 0.85)), 0.8)) * (1.0 - pow(t, 6.0))
		var wave := 1.0 + 0.09 * sin(t * 17.0 + turn * 5.0)
		var bend := clampf(t * 1.6, 0.0, 1.0) * t
		var shade := tone.darkened(0.3 * (1.0 - minf(t * 2.5, 1.0)))
		shade = shade.lerp(LEAF_YELLOW, 0.5 * pow(t, 6.0))
		for u: float in [-1.0, 0.0, 1.0]:
			var lift := up * wide * 0.55 * absf(u)
			var spot := at + side * u * wide * wave + lift
			var normal := (up - side * u * 0.55).normalized()
			b.point(spot, normal, Vector2(u, t), Color(shade, bend))
		at += forward * length / PARTS
	for s in PARTS:
		for u in 2:
			var a := first + s * 3 + u
			b.triangle(a, a + 3, a + 4)
			b.triangle(a, a + 4, a + 1)
	_flag(b, first, b.vertices.size())


## Une hampe fine, des rayons, et au bout de chacun une petite fleur à cinq pétales.
static func _scape(
	b: Shapes.Builder, rng: RandomNumberGenerator, turn: float, tall: float, drift: float
) -> void:
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var stem := LEAF.lerp(Color(0.52, 0.56, 0.30), 0.5)
	var path := func(t: float) -> Vector3: return out * drift * t * t + Vector3.UP * tall * t
	for s in 5:
		var t := s / 5.0
		var next := (s + 1) / 5.0
		_stalk(b, path.call(t), path.call(next), lerpf(0.0085, 0.0055, t), stem, t * t, next * next)
	var head: Vector3 = path.call(1.0)
	for k in 13:
		var around := k * 2.39996
		var spread := sqrt((k + 0.5) / 13.0)
		var way := Vector3(cos(around) * spread, 0.0, sin(around) * spread)
		var tip := head + way * 0.105 + Vector3.UP * (0.075 - 0.04 * spread * spread)
		_stalk(b, head, tip, 0.0022, stem, 1.0, 1.0)
		var tone := FLOWER.lerp(Color(0.90, 0.82, 0.92), rng.randf() * 0.6)
		var face := (Vector3.UP + way * 0.6).normalized()
		var across := face.cross(Vector3.RIGHT).normalized()
		var along := face.cross(across)
		var eye_tone := Color(0.55, 0.36, 0.56, 1.0)
		var heart := b.point(tip + face * 0.004, face, Vector2.ONE * 0.5, eye_tone)
		for p in 5:
			var angle := TAU * p / 5.0 + around
			var ring: Array[int] = []
			for d: float in [-0.5, 0.0, 0.5]:
				var a := angle + d * 1.0
				var reach := 0.031 if d == 0.0 else 0.025
				var spot := tip + (across * cos(a) + along * sin(a)) * reach + face * 0.008
				ring.append(b.point(spot, face, Vector2.ONE * 0.5, Color(tone, 1.0)))
			b.triangle(heart, ring[0], ring[1])
			b.triangle(heart, ring[1], ring[2])


## Un tronçon de tige à trois pans.
static func _stalk(
	b: Shapes.Builder,
	from: Vector3,
	to: Vector3,
	radius: float,
	tone: Color,
	low: float,
	high: float
) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK).normalized()
	var first := b.vertices.size()
	for k in 3:
		var normal := side.rotated(along, TAU * k / 3.0)
		b.point(from + normal * radius, normal, Vector2.ONE * 0.5, Color(tone, low))
		b.point(to + normal * radius * 0.85, normal, Vector2.ONE * 0.5, Color(tone, high))
	for k in 3:
		var a := first + k * 2
		var c := first + (k + 1) % 3 * 2
		b.triangle(a, a + 1, c + 1)
		b.triangle(a, c + 1, c)


## Marque les sommets de limbe (UV2.x = 1) pour les nervures et le revers.
static func _flag(b: Shapes.Builder, from: int, to: int) -> void:
	b.sides_.resize(to)
	for i in range(from, to):
		b.sides_[i] = Vector2.RIGHT


## Un tubercule de vingt centimètres : renflé, tordu, crevassé, la terre restée dans les creux et
## trois radicelles au bout.
static func _tuber_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 16
	const RINGS := 14
	var skin := Color(0.29, 0.21, 0.14)
	var point := func(ring: int, side: int) -> Array:
		var t := float(ring) / RINGS
		var turn := TAU * (side % SIDES) / SIDES
		var lump := 0.16 * sin(turn * 2.0 + t * 7.0) + 0.10 * sin(turn * 3.0 - t * 13.0)
		var crease := 0.07 * sin(t * 38.0 + sin(turn * 2.0))
		var radius := 0.048 * pow(sin(PI * pow(t, 0.8)), 0.6) * (1.0 + lump + crease)
		var bend := Vector3(0.018 * sin(t * PI * 1.4), 0.0, 0.012 * sin(t * PI * 2.2))
		var spot := bend + Vector3(cos(turn) * radius, (t - 0.5) * 0.2, sin(turn) * radius)
		var speck := 0.5 + 0.5 * sin(ring * 12.9 + side % SIDES * 78.2)
		var dirt := clampf(0.35 - lump * 2.0 - crease * 5.0 + 0.4 * speck * speck, 0.0, 1.0)
		return [spot, skin.lerp(EARTH, dirt)]
	for ring in RINGS:
		for side in SIDES:
			var a: Array = point.call(ring, side)
			var b: Array = point.call(ring + 1, side)
			var c: Array = point.call(ring + 1, side + 1)
			var d: Array = point.call(ring, side + 1)
			for corner: Array in [a, c, b, a, d, c]:
				tool.set_color(corner[1])
				tool.add_vertex(corner[0])
	for k in 3:
		var turn := TAU * k / 3.0
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var from := Vector3(0.0, 0.094, 0.0)
		var side := Vector3(-out.z, 0.0, out.x) * 0.003
		tool.set_color(EARTH)
		for vertex: Vector3 in [from - side, from + side, from + out * 0.05 + Vector3.UP * 0.05]:
			tool.add_vertex(vertex)
	tool.index()
	tool.generate_normals()
	var material := _matte(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()
