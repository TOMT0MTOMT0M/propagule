extends RefCounted
## Low berry shrub (bog bilberry habit), drawn for the edible plants of the undergrowth: thin kinked
## twigs, many small obovate leaves, one to three flattened berries hanging under a twig, each with the
## sunken dark crown of its old calyx. Read by `plant.gdshader`: UV2.x is the part, COLOR.a a per-organ
## draw. Its own generator: the bush never moves the rest of the scenery.

const Shapes := preload("res://landscape/shapes.gd")

const WOOD := 0.0
const LEAF := 1.0
const BERRY := 2.0

## Three habits: low and spreading, upright, leaning to one side. `wide`/`tall` in metres, `lean` is the
## sideways drift of the crown, `red` the share of turned leaves.
const VARIANTS := [
	{"wide": 0.27, "tall": 0.23, "stems": 9, "lean": 0.0, "lift": 0.045, "red": 0.02, "leaf": 1.0},
	{"wide": 0.11, "tall": 0.47, "stems": 8, "lean": 0.0, "lift": 0.085, "red": 0.01, "leaf": 1.05},
	{"wide": 0.17, "tall": 0.34, "stems": 8, "lean": 0.16, "lift": 0.065, "red": 0.025, "leaf": 1.0},
]
const MAX_LEAVES := 490
const BERRIES := 42
## Share of the fruit groups carried on the rim of the foliage; the others sit inside and under it.
const OUTER := 0.75


static func build(variant: int, fruit: Color) -> ArrayMesh:
	var v: Dictionary = VARIANTS[variant % VARIANTS.size()]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5200 + variant * 37
	var b := Shapes.Builder.new()
	var twigs: Array = []
	for stem in int(v.stems):
		var turn: float = TAU * stem / v.stems + rng.randf_range(-0.35, 0.35)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		# A leaning bush grows mostly towards one side.
		var favour := 1.0 + signf(v.lean) * 0.55 * out.x
		var far: float = v.wide * rng.randf_range(0.35, 1.0) * favour
		var tall: float = v.tall * rng.randf_range(0.62, 1.1) * (1.15 - 0.3 * far / (v.wide * favour))
		var foot := out * rng.randf_range(0.008, 0.045) + Vector3.DOWN * 0.02
		var main := _kinked(rng, foot, out * far + Vector3.UP * tall, 5, 0.022)
		_wood(b, main, 0.0036, 0.0013, 0.0, 0.75)
		twigs.append([main, 2])
		for node in range(1, 5):
			var side := out.rotated(Vector3.UP, (1.3 if node % 2 else -1.3) + rng.randf_range(-0.7, 0.7))
			var reach: float = rng.randf_range(0.05, 0.11) * (1.0 - 0.08 * node)
			var tip: Vector3 = main[node] + side * reach + Vector3.UP * rng.randf_range(0.005, v.lift)
			var twig := _kinked(rng, main[node], tip, 3, 0.008)
			_wood(b, twig, 0.0018, 0.0009, 0.45, 1.0)
			twigs.append([twig, 0])

	var clear := _fruit(b, rng, twigs, v, fruit)

	# Leaves, spread evenly over every twig: they make the mass of the bush, and stand back from the fruit.
	var spots: Array = []
	for twig: Array in twigs:
		var path: PackedVector3Array = twig[0]
		var last := path.size() - 1
		for i in range(int(twig[1]), last):
			for k in 5:
				var at := path[i].lerp(path[i + 1], (k + rng.randf()) / 5.0)
				spots.append([at, (path[i + 1] - path[i]).normalized(), false])
		for k in 2:
			spots.append([path[last], (path[last] - path[last - 1]).normalized(), true])
	var keep := minf(1.0, float(MAX_LEAVES) / spots.size())
	var owed := 0.0
	for spot: Array in spots:
		owed += keep
		if owed < 1.0:
			continue
		owed -= 1.0
		_leaf(b, rng, spot[0], spot[1], v, spot[2], clear)

	# The whole crown drifts sideways, the foot stays where it is.
	if v.lean > 0.0:
		for i in b.vertices.size():
			var at: Vector3 = b.vertices[i]
			var h := clampf(at.y / v.tall, 0.0, 1.3)
			b.vertices[i] = at + Vector3(v.lean * h * h, -0.25 * v.lean * h * h * h, 0.0)
	return b.commit(ArrayMesh.new())


## Fruit in groups of one to three, spread over the whole bush and mostly on its rim, never heaped on
## top. Returns [centre, radius] of every berry so that the leaves leave it in sight.
static func _fruit(
	b: Shapes.Builder, rng: RandomNumberGenerator, twigs: Array, v: Dictionary, fruit: Color
) -> Array:
	var spots: Array = []
	for twig: Array in twigs:
		var path: PackedVector3Array = twig[0]
		for i in range(maxi(1, int(twig[1])), path.size() - 1):
			for k in 3:
				spots.append(path[i].lerp(path[i + 1], (k + 0.5) / 3.0))
		spots.append(path[path.size() - 1])
	# How far out the bush reaches in the direction and at the height of each spot.
	var rim: Array = []
	var inner: Array = []
	for at: Vector3 in spots:
		if at.y > v.tall * 0.9 or at.y < v.tall * 0.22:
			continue
		var edge := 0.001
		for other: Vector3 in spots:
			if absf(other.y - at.y) < 0.05 and Vector2(other.x, other.z).angle_to(Vector2(at.x, at.z)) ** 2 < 0.25:
				edge = maxf(edge, Vector2(other.x, other.z).length())
		(rim if Vector2(at.x, at.z).length() > edge * 0.78 else inner).append(at)

	var taken: Array = []
	var clear: Array = []
	var count := 0
	var group := 0
	while count < BERRIES:
		group += 1
		var outer := (fmod(group * OUTER, 1.0) < OUTER and not rim.is_empty()) or inner.is_empty()
		var pool: Array = rim if outer else inner
		# The candidate farthest from the groups already placed, out of a few draws.
		var from := Vector3.ZERO
		var best := -1.0
		for draw in 12:
			var at: Vector3 = pool[rng.randi_range(0, pool.size() - 1)]
			var near := 1.0
			for other: Vector3 in taken:
				near = minf(near, at.distance_to(other))
			if near > best:
				best = near
				from = at
		taken.append(from)
		var out := Vector3(from.x, 0.0, from.z).normalized()
		var side := out.cross(Vector3.UP)
		var heart := from + out * (rng.randf_range(0.022, 0.038) if outer else 0.008) + Vector3.DOWN * rng.randf_range(0.008, 0.022)
		var size := rng.randi_range(1, 3)
		for n in size:
			if count >= BERRIES:
				break
			var girth := rng.randf_range(0.0105, 0.0150)
			var at := (
				heart
				+ side * (n - (size - 1) * 0.5) * 0.026
				+ Vector3.DOWN * (0.010 if n == 1 else 0.0)
				+ out * rng.randf_range(-0.006, 0.008)
			)
			var color := Color(fruit, rng.randf())
			var ripe := rng.randf()
			if ripe < 0.10:
				color = Color(0.17, 0.23, 0.050, color.a).lerp(Color(0.22, 0.060, 0.055, color.a), ripe * 10.0)
				girth *= 0.75
			var stalk := Color(0.11, 0.022, 0.018, 0.5)
			_tube(b, PackedVector3Array([from, at + Vector3.UP * girth * 0.6]), 0.0012, 0.0009, stalk, stalk)
			var lean := Vector3(rng.randf_range(-0.4, 0.4), 1.0, rng.randf_range(-0.4, 0.4)).normalized()
			# The calyx end looks down and outwards.
			_berry(b, at, lean - out * 0.55, girth, color)
			clear.append([at, girth])
			count += 1
	return clear


static func _point(b: Shapes.Builder, at: Vector3, normal: Vector3, uv: Vector2, color: Color, part: float) -> int:
	b.sides_.append(Vector2(part, 0.0))
	return b.point(at, normal, uv, color)


## A twig bent at every node: never a straight pipe.
static func _kinked(rng: RandomNumberGenerator, from: Vector3, to: Vector3, nodes: int, jolt: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	for i in nodes + 1:
		var t := float(i) / nodes
		var at := from.lerp(to, t)
		at.y += sin(t * PI) * from.distance_to(to) * 0.14
		if i > 0 and i < nodes:
			var sign_ := 1.0 if i % 2 else -1.0
			at += Vector3(rng.randf_range(0.4, 1.0) * sign_, rng.randf_range(-0.4, 0.4), rng.randf_range(0.4, 1.0) * -sign_) * jolt
		path.append(at)
	return path


## `age` 0 at the foot to 1 at the young green end.
static func _wood(b: Shapes.Builder, path: PackedVector3Array, from: float, to: float, age0: float, age1: float) -> void:
	var old := Color(0.085, 0.040, 0.022, 0.5)
	var young := Color(0.075, 0.095, 0.024, 0.5)
	_tube(b, path, from, to, old.lerp(young, age0 * age0), old.lerp(young, age1 * age1))


static func _tube(b: Shapes.Builder, path: PackedVector3Array, from: float, to: float, c0: Color, c1: Color) -> void:
	var previous := -1
	for i in path.size():
		var t := float(i) / (path.size() - 1)
		var way := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := way.cross(Vector3.RIGHT if absf(way.x) < 0.8 else Vector3.UP).normalized()
		var up := way.cross(side)
		var first := b.vertices.size()
		for k in 4:
			var a := TAU * k / 3.0
			var normal := side * cos(a) + up * sin(a)
			_point(b, path[i] + normal * lerpf(from, to, t), normal, Vector2(k / 3.0, t), c0.lerp(c1, t), WOOD)
		if previous >= 0:
			for k in 3:
				b.triangle(previous + k, previous + k + 1, first + k)
				b.triangle(previous + k + 1, first + k + 1, first + k)
		previous = first


## One leaf: a card folded along its midrib, two triangles a side. The shader cuts its obovate outline
## from UV = (across -1..1, along 0..1). A leaf that would hide a berry is not grown.
static func _leaf(
	b: Shapes.Builder, rng: RandomNumberGenerator, node: Vector3, along: Vector3, v: Dictionary,
	young: bool, clear: Array
) -> void:
	var aside := along.cross(Vector3.UP).normalized()
	if aside.length_squared() < 0.5:
		aside = Vector3.RIGHT
	aside = aside.rotated(along, rng.randf_range(-1.4, 1.4))
	if rng.randf() < 0.5:
		aside = -aside
	var way := (aside + along * rng.randf_range(0.2, 1.1) + Vector3.UP * rng.randf_range(-0.35, 0.6)).normalized()
	var side := way.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.5:
		side = Vector3.RIGHT
	side = side.rotated(way, rng.randf_range(-0.8, 0.8))
	var face := side.cross(way).normalized()
	if face.y < 0.0:
		face = -face
		side = -side
	var long: float = rng.randf_range(0.029, 0.045) * v.leaf * (0.72 if young else 1.0)
	var half := long * rng.randf_range(0.31, 0.37)
	var draw := rng.randf()
	var color := Color(0.105, 0.175, 0.028).lerp(Color(0.075, 0.145, 0.040), rng.randf())
	if young:
		color = color.lerp(Color(0.16, 0.20, 0.028), 0.6)
	elif draw < v.red:
		color = Color(0.110, 0.045, 0.024).lerp(Color(0.085, 0.060, 0.026), rng.randf())
	elif draw < v.red + 0.008:
		color = Color(0.19, 0.155, 0.032)
	color *= rng.randf_range(0.82, 1.18)
	color.a = rng.randf()
	var cup := rng.randf_range(0.18, 0.36)
	var root := node + way * 0.004
	var middle := root + way * long * 0.55
	for berry: Array in clear:
		var at: Vector3 = berry[0]
		if middle.distance_to(at) < float(berry[1]) + long * 0.42:
			return
		# Nothing in front of the fruit, seen from outside the bush.
		var out := Vector3(at.x, 0.0, at.z).normalized()
		var off := middle - at
		var depth := off.dot(out)
		if depth > 0.0 and depth < 0.07 and (off - out * depth).length() < float(berry[1]) + long * 0.25:
			return
	var first := b.vertices.size()
	for t: float in [0.0, 1.0]:
		var mid := root + way * long * t - face * long * 0.10 * t * t
		for s: float in [-1.0, 0.0, 1.0]:
			_point(b, mid + side * half * s + face * half * cup * absf(s), (face - side * s * cup).normalized(), Vector2(s, t), color, LEAF)
	for k in 2:
		b.triangle(first + k, first + 3 + k, first + k + 1)
		b.triangle(first + k + 1, first + 3 + k, first + 4 + k)


## Slightly flattened, with the sunken crown at the far end. UV = (around, 0 stalk .. 1 crown).
static func _berry(b: Shapes.Builder, at: Vector3, up: Vector3, girth: float, color: Color) -> void:
	var y := up.normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.FORWARD).normalized()
	var z := x.cross(y)
	# radius, height in units of `girth`, UV.y: stalk pole, three rings, crown frill, sunken centre
	var rings := [[0.72, 0.68, 0.16], [1.02, 0.04, 0.45], [0.76, -0.66, 0.70], [0.34, -0.96, 0.90]]
	var top := _point(b, at + y * 0.84 * girth, y, Vector2(0.5, 0.0), color, BERRY)
	var first := b.vertices.size()
	for j in rings.size():
		for i in 8:
			var a := TAU * i / 7.0
			var rim := x * cos(a) + z * sin(a)
			var r: float = rings[j][0]
			# The crown is a frill of small teeth.
			if j == 3:
				r *= 1.3 if i % 2 else 0.95
			var h: float = rings[j][1]
			var normal := (rim * r + y * h).normalized() if j < 3 else (-y + rim * 0.9).normalized()
			_point(b, at + (rim * r + y * h) * girth, normal, Vector2(i / 7.0, rings[j][2]), color, BERRY)
	var end := _point(b, at - y * 0.76 * girth, -y, Vector2(0.5, 1.0), color, BERRY)
	for i in 7:
		b.triangle(top, first + i, first + i + 1)
		for j in rings.size() - 1:
			var k := first + j * 8 + i
			b.triangle(k, k + 8, k + 1)
			b.triangle(k + 1, k + 8, k + 9)
		var low := first + 3 * 8 + i
		b.triangle(low, end, low + 1)
