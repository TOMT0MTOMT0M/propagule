extends RefCounted
## A clump of seven toadstools: wavy, split or upturned caps at three ages, gills, fibrous stems with a
## swollen foot, sometimes a torn ring, and small flat warts on some caps only. Read by
## `toadstool.gdshader`: UV.x is 4 × part + turn (0..1), UV.y the distance from the centre (cap, gills,
## wart) or the height along the stem. Parts: 0 cap, 1 gills, 2 stem and ring, 3 wart.

const Shapes := preload("res://landscape/shapes.gd")
const SIDES := 26
const CAP_RINGS := 7
const GILL := Color(0.36, 0.27, 0.15, 0.1)
const STEM := Color(0.62, 0.55, 0.40, 0.1)
const WART := Color(0.42, 0.35, 0.22, 0.1)


## `draws` holds ten values per toadstool: place (2), size, height ratio, lean (2), unused, age, tilt,
## blend of the cap colour.
static func build(draws: PackedFloat32Array, place_cap: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(draws)
	var b := Shapes.Builder.new()
	var spots := _spread(draws)
	for index in 7:
		var d := draws.slice(index * 10, index * 10 + 10)
		var at := Vector3(spots[index].x, -0.01, spots[index].y)
		var size := d[2]
		var tall := size * d[3]
		var lean := Vector3(d[4], 0.0, d[5]) * size * 0.25
		var cap := place_cap.lerp(Color(0.62, 0.40, 0.12), d[9] * 0.8)
		# Young bells for the small ones, open and flattened for the big ones.
		var age := 0 if size < 0.04 else (2 if rng.randf() < 0.3 else 1)
		var head := at + Vector3.UP * tall + lean
		var tilt := Basis.from_euler(Vector3(rng.randfn() * 0.17, rng.randf() * TAU, rng.randfn() * 0.17))
		_stem(b, rng, at, head, lean, size, age == 1 and rng.randf() < 0.6)
		_cap(b, rng, head, tilt, size, age, Color(cap, 0.3))
	return b.commit(ArrayMesh.new())


## Where the feet stand: caps at about the same height are pushed apart so they do not cross.
static func _spread(draws: PackedFloat32Array) -> PackedVector2Array:
	var spots := PackedVector2Array()
	for i in 7:
		spots.append(Vector2(draws[i * 10], draws[i * 10 + 1]) * 0.09)
	for pass_ in 12:
		for i in 7:
			for j in i:
				var a := draws[i * 10 + 2]
				var b := draws[j * 10 + 2]
				if absf(a * draws[i * 10 + 3] - b * draws[j * 10 + 3]) > 0.55 * maxf(a, b):
					continue
				var away := spots[i] - spots[j]
				var short := (a + b) * 1.12 - away.length()
				if short > 0.0:
					var push := (away.normalized() if away.length() > 0.001 else Vector2.from_angle(i * 2.4)) * short * 0.5
					spots[i] += push
					spots[j] -= push
	return spots


static func _uv(part: int, turn: float, r: float) -> Vector2:
	return Vector2(part * 4.0 + turn, r)


static func _cap(b: Shapes.Builder, rng: RandomNumberGenerator, head: Vector3, tilt: Basis, size: float, age: int, color: Color) -> void:
	var radius: float = size * [0.72, 1.0, 1.12][age]
	var high: float = size * [0.92, 0.55, 0.26][age]
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var p3 := rng.randf() * TAU
	var split := rng.randf() * TAU if age > 0 and rng.randf() < 0.7 else -10.0
	var at := func(r: float, a: float) -> Vector3:
		var wide: float = radius * (1.0 + (0.075 * sin(2.0 * a + p1) + 0.045 * sin(5.0 * a + p2)) * (1.1 if age == 2 else 1.0))
		if split > -9.0:
			wide *= 1.0 - 0.26 * exp(-pow(angle_difference(a, split) / 0.13, 2.0)) * smoothstep(0.45, 1.0, r)
		var y: float = high * pow(maxf(1.0 - r * r, 0.0), [0.55, 0.75, 1.0][age])
		if age == 0:
			y -= size * 0.12 * smoothstep(0.85, 1.0, r)
		elif age == 2:
			y += size * 0.22 * smoothstep(0.6, 1.0, r) - high * 0.3 * (1.0 - smoothstep(0.0, 0.35, r))
		y += r * r * r * size * (0.09 if age == 2 else 0.075) * sin(3.0 * a + p3)
		return head + tilt * Vector3(cos(a) * r * wide, y - high * 0.3, sin(a) * r * wide)
	var rows: Array[int] = []
	for j in CAP_RINGS + 1:
		var r := pow(float(j) / CAP_RINGS, 0.8)
		var first := b.vertices.size()
		rows.append(first)
		for i in SIDES + 1:
			var a := TAU * (i % SIDES) / SIDES
			var rr := maxf(r, 0.03)
			var out: Vector3 = at.call(rr + 0.03, a) - at.call(rr - 0.02, a)
			var round_: Vector3 = at.call(rr, a + 0.05) - at.call(rr, a - 0.05)
			var n := round_.cross(out).normalized()
			if n.dot(tilt.y) < -0.2:
				n = -n
			b.point(at.call(r, a), n if j > 0 else tilt.y, _uv(0, float(i) / SIDES, r), color)
	for j in CAP_RINGS:
		for i in SIDES:
			b.triangle(rows[j] + i + 1, rows[j + 1] + i + 1, rows[j + 1] + i)
			if j > 0:
				b.triangle(rows[j] + i, rows[j] + i + 1, rows[j + 1] + i)
	# Gills: from the rim back up to the head of the stem.
	var under: Array[int] = []
	for j in 3:
		under.append(b.vertices.size())
		for i in SIDES + 1:
			var a := TAU * (i % SIDES) / SIDES
			var rim: Vector3 = at.call(1.0, a)
			var neck := head + tilt * Vector3(cos(a) * size * 0.19, -high * 0.18, sin(a) * size * 0.19)
			var p: Vector3 = rim.lerp(neck, j * 0.5) - tilt.y * size * [0.09, 0.10, 0.0][j]
			var tone := GILL if i % 2 else GILL.darkened(0.45)
			b.point(p, -tilt.y, _uv(1, float(i) / SIDES, 1.0 - j * 0.4), Color(tone, 0.1))
	# The flesh seen at the rim: a cap is thick, not a leaf.
	var edge := b.vertices.size()
	for i in SIDES + 1:
		var a := TAU * (i % SIDES) / SIDES
		var rim: Vector3 = at.call(1.0, a)
		var n := (tilt * Vector3(cos(a), -0.25, sin(a))).normalized()
		var flesh := Color(color.darkened(0.2), 0.1)
		b.point(rim, n, _uv(0, float(i) / SIDES, 0.98), flesh)
		b.point(rim - tilt.y * size * 0.09, n, _uv(0, float(i) / SIDES, 0.98), flesh)
	for i in SIDES:
		var k := edge + i * 2
		b.triangle(k, k + 1, k + 2)
		b.triangle(k + 1, k + 3, k + 2)
	for j in 2:
		for i in SIDES:
			b.triangle(under[j] + i, under[j + 1] + i, under[j] + i + 1)
			b.triangle(under[j] + i + 1, under[j + 1] + i, under[j + 1] + i + 1)
	if rng.randf() < 0.45:
		for k in rng.randi_range(8, 16):
			_wart(b, rng, at, tilt, size)


## A flat irregular flake of veil left on the skin.
static func _wart(b: Shapes.Builder, rng: RandomNumberGenerator, at: Callable, tilt: Basis, size: float) -> void:
	var r := rng.randf_range(0.05, 0.75)
	var a := rng.randf() * TAU
	var wide := size * rng.randf_range(0.045, 0.12) * (1.15 - r * 0.5)
	var centre: Vector3 = at.call(r, a)
	var out: Vector3 = at.call(r + 0.05, a) - at.call(r - 0.02, a)
	var round_: Vector3 = at.call(r, a + 0.1) - at.call(r, a - 0.1)
	var n := round_.cross(out).normalized()
	if n.dot(tilt.y) < 0.0:
		n = -n
	var u := out.normalized()
	var v := n.cross(u)
	var middle := b.point(centre + n * (size * 0.035), n, _uv(3, 0.5, r), WART)
	var first := b.vertices.size()
	var corners := rng.randi_range(5, 7)
	for k in corners:
		var turn := TAU * (k + rng.randf_range(-0.35, 0.35)) / corners
		var reach := wide * rng.randf_range(0.45, 1.25)
		var p := centre + (u * cos(turn) + v * sin(turn)) * reach
		b.point(p + n * size * 0.012, (n + (p - centre).normalized() * 0.8).normalized(), _uv(3, 0.5, r), WART.darkened(0.3))
	for k in corners:
		b.triangle(middle, first + k, first + (k + 1) % corners)


static func _stem(b: Shapes.Builder, rng: RandomNumberGenerator, foot: Vector3, head: Vector3, lean: Vector3, size: float, ringed: bool) -> void:
	const AROUND := 9
	const HEIGHTS := [0.0, 0.08, 0.2, 0.4, 0.62, 0.82, 1.0]
	const THICK := [0.34, 0.41, 0.31, 0.23, 0.205, 0.19, 0.20]
	var middle := foot.lerp(head, 0.5) - lean * 0.1
	var axis := func(t: float) -> Vector3:
		return foot.lerp(middle, t).lerp(middle.lerp(head, t), t)
	var rows: Array[int] = []
	for j in HEIGHTS.size():
		var t: float = HEIGHTS[j]
		var c: Vector3 = axis.call(t)
		rows.append(b.vertices.size())
		for i in AROUND + 1:
			var a := TAU * (i % AROUND) / AROUND
			var out := Vector3(cos(a), 0.0, sin(a))
			var rough := 1.0 + 0.09 * sin(a * 3.0 + t * 7.0 + size * 900.0)
			b.point(c + out * size * THICK[j] * rough, out, _uv(2, float(i) / AROUND, t), STEM)
	for j in HEIGHTS.size() - 1:
		for i in AROUND:
			b.triangle(rows[j] + i, rows[j] + i + 1, rows[j + 1] + i)
			b.triangle(rows[j] + i + 1, rows[j + 1] + i + 1, rows[j + 1] + i)
	if not ringed:
		return
	var high: Vector3 = axis.call(0.72)
	var low: Vector3 = axis.call(0.60)
	var top := b.vertices.size()
	for i in AROUND * 2 + 1:
		var a := TAU * (i % (AROUND * 2)) / (AROUND * 2)
		var out := Vector3(cos(a), 0.0, sin(a))
		var torn := rng.randf_range(0.0, 1.0)
		b.point(high + out * size * 0.21, out, _uv(2, float(i) / (AROUND * 2), 0.9), STEM)
		b.point(low.lerp(high, torn * 0.7) + out * size * (0.28 + 0.07 * torn), (out + Vector3.UP * 0.5).normalized(), _uv(2, float(i) / (AROUND * 2), 0.8), STEM.lightened(0.12))
	for i in AROUND * 2:
		var k := top + i * 2
		b.triangle(k, k + 1, k + 2)
		b.triangle(k + 1, k + 3, k + 2)
