extends RefCounted
## Shapes of the forest floor of the open world (spec 027): ferns, young trees, fallen trunks,
## stumps,
## torn root plates, branches. Pure geometry, safe on a thread; same seed, same shape. Real size, in
## metres. `open_understory.gd` sows them.
##
## Leaves: vertices as `Shapes` and `tree_forms.gd` (COLOR r depth, g suppleness, b draw, a
## phase), for
## `foliage.gdshader`; fern fronds use the four strips of layer "fern" (tools/fern_texture.py).
## Dead wood: vertices as told by `deadwood.gdshader`. Lying wood has its axis along x, its origin
## on
## the ground under its middle, and is already a little sunk.

## Strips of the fern layer.
enum { SHIELD, LADY, OAK_FERN, WITHERED }

const Shapes := preload("../shapes.gd")
const Trees := preload("tree_forms.gd")
const Species := preload("species.gd")

const WOOD := 0.0
const EARTH := 1.0
const FUNGUS := 2.0

## Young trees: what changes from the "young" port of their species, small then tall. Sprigs keep
## nearly their real size: a sapling has few of them, not tiny ones.
const SAPLINGS := {
	"beech":
	[
		{"tall": 1.6, "spread": 0.8, "limbs": 9, "card": 0.5, "per_puff": 2, "far": 0.85},
		{"tall": 2.9, "spread": 1.25, "limbs": 14, "card": 0.6, "per_puff": 2, "far": 1.1},
	],
	"oak":
	[
		{
			"tall": 1.4,
			"spread": 0.75,
			"limbs": 7,
			"card": 0.42,
			"per_puff": 3,
			"puff": 0.26,
			"far": 0.7
		},
		{
			"tall": 2.6,
			"spread": 1.25,
			"limbs": 11,
			"card": 0.5,
			"per_puff": 3,
			"puff": 0.34,
			"far": 0.9
		},
	],
	"spruce":
	[
		{"scale": 0.36, "tall": 3.6, "spread": 1.35, "limbs": 36, "card": 0.8, "first": 0.02},
		{"scale": 0.72, "tall": 3.9, "spread": 1.3, "limbs": 46, "card": 0.7, "first": 0.02},
	],
	"birch":
	[
		{"tall": 1.8, "spread": 0.6, "limbs": 12, "card": 0.36, "first": 0.15, "style": "layer"},
		{"tall": 3.2, "spread": 0.9, "limbs": 20, "card": 0.42, "first": 0.15, "style": "layer"},
	],
	"holm_oak":
	[
		{
			"tall": 0.9,
			"spread": 0.55,
			"limbs": 9,
			"card": 0.4,
			"puff": 0.2,
			"per_puff": 5,
			"far": 0.6
		},
		{
			"tall": 1.5,
			"spread": 0.9,
			"limbs": 13,
			"card": 0.45,
			"puff": 0.26,
			"per_puff": 6,
			"far": 0.8
		},
	],
}


## Triangles of dead wood, with every channel its shader reads.
class Solid:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var matters := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func point(
		at: Vector3,
		normal: Vector3,
		along: Vector3,
		uv: Vector2,
		color: Color,
		matter := Vector2.ZERO
	) -> int:
		vertices.append(at)
		normals.append(normal)
		tangents.append_array([along.x, along.y, along.z, 1.0])
		uvs.append(uv)
		colors.append(color)
		matters.append(matter)
		return vertices.size() - 1

	func triangle(a: int, b: int, c: int) -> void:
		var face := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])

	## Two rows of `row` points each, joined.
	func join(first: int, second: int, row: int) -> void:
		for k in row - 1:
			triangle(first + k, first + k + 1, second + k)
			triangle(first + k + 1, second + k + 1, second + k)

	## A round stem. `swell(ring, angle)` widens it, `tone(ring, angle)` paints it. Returns the first
	## vertex of its last ring.
	func tube(
		path: PackedVector3Array,
		radii: PackedFloat32Array,
		sides: int,
		swell: Callable,
		tone: Callable
	) -> int:
		var side := Vector3.UP
		var reps := maxf(roundf(TAU * radii[mini(1, radii.size() - 1)] / 0.8), 1.0)
		var run := 0.0
		var start := vertices.size()
		for i in path.size():
			var forward := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
			forward = forward.normalized()
			side = side - forward * side.dot(forward)
			if side.length_squared() < 0.01:
				side = forward.cross(Vector3.FORWARD)
			side = side.normalized()
			var up := forward.cross(side)
			if i > 0:
				run += path[i].distance_to(path[i - 1])
			for k in sides + 1:
				var angle := TAU * (k % sides) / sides
				var out := side * cos(angle) + up * sin(angle)
				var around := up * cos(angle) - side * sin(angle)
				var uv := Vector2(float(k) / sides * reps, -run / 1.6)
				var at := path[i] + out * radii[i] * float(swell.call(i, angle))
				point(at, out, around, uv, tone.call(i, angle))
			if i > 0:
				join(vertices.size() - 2 * (sides + 1), vertices.size() - sides - 1, sides + 1)
		smooth(start, sides + 1)
		return vertices.size() - sides - 1

	## Normals of the vertices from `start` on, from their triangles; the two edges of each row of
	## `row` points are one seam.
	func smooth(start: int, row := 0) -> void:
		var sums := PackedVector3Array()
		sums.resize(vertices.size() - start)
		for t in range(0, indices.size(), 3):
			if indices[t] < start:
				continue
			var a := vertices[indices[t]]
			var face := (vertices[indices[t + 2]] - a).cross(vertices[indices[t + 1]] - a)
			for k in 3:
				sums[indices[t + k] - start] += face
		if row > 0:
			for i in range(0, sums.size() - row + 1, row):
				var both := sums[i] + sums[i + row - 1]
				sums[i] = both
				sums[i + row - 1] = both
		for i in sums.size():
			if sums[i].length_squared() > 1e-14:
				normals[start + i] = sums[i].normalized()

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = matters
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


static func _dice(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func _grain(seed_value: int, pace: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = pace
	return noise


# --- Leaves --------------------------------------------------------------------------------------


## A crown of fronds that rise together, then arch out (shield fern, ostrich fern). `rank` 1: fewer
## fronds, flat, for the middle distance. `rust`: brown fronds of last year on the ground, the
## last one still half standing if there are three. `curls`: young fronds still rolled up. `open`:
## how far the fronds lie out, for an old crown.
static func fern(
	seed_value: int,
	rank: int,
	strip: int,
	fronds: int,
	long: float,
	rust := 2,
	curls := 0,
	open := 0.0
) -> ArrayMesh:
	var rng := _dice(seed_value)
	var b := Shapes.Builder.new()
	for index in fronds + rust:
		var dead := index >= fronds
		var turn := index * 2.399 + rng.randf_range(-0.3, 0.3)
		var length := long * rng.randf_range(0.72, 1.12)
		var inner := float(index) / fronds
		# The youngest stand upright in the middle, the oldest hang outside.
		var lift := lerpf(0.62, 0.14, inner) + rng.randf_range(-0.08, 0.08) + open
		var arch := lerpf(1.35, 0.95, inner) + rng.randf_range(-0.15, 0.2)
		var root := Vector3(cos(turn), 0.0, sin(turn)) * 0.05
		if dead:
			lift = 1.15
			arch = 0.75
			length *= 0.8
			if index - fronds == 2:
				lift = 0.75
				arch = 1.5
		elif rank == 1 and index % 3 == 2:
			continue
		var tone := Color(1.0, 1.0, rng.randf(), rng.randf())
		_frond(b, rng, root, turn, length, lift, arch, WITHERED if dead else strip, rank, tone)
	for index in curls if rank == 0 else 0:
		var turn := index * 2.6 + rng.randf()
		_crosier(b, rng, turn, long * rng.randf_range(0.45, 0.85))
	return b.commit(ArrayMesh.new())


## A frond still rolled up: a stalk and its curl, painted with the bare stalk of the oak fern.
static func _crosier(
	b: Shapes.Builder, rng: RandomNumberGenerator, turn: float, high: float
) -> void:
	const SIDES := 5
	const STEPS := 20
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var side := Vector3(-out.z, 0.0, out.x)
	var at := out * 0.04 - Vector3.UP * 0.02
	var curl := high * rng.randf_range(0.10, 0.13)
	var tint := rng.randf_range(0.7, 1.0)
	var angle := rng.randf_range(0.0, 0.2)
	var previous := -1
	for s in STEPS + 1:
		var t := float(s) / STEPS
		var roll := maxf((t - 0.4) / 0.6, 0.0)
		var forward := out * sin(angle) + Vector3.UP * cos(angle)
		var across := out * cos(angle) - Vector3.UP * sin(angle)
		# Thickest in the curl, where the folded blade is.
		var thick := (
			high * lerpf(0.017, 0.030, smoothstep(0.35, 0.6, t)) * (1.0 - 0.6 * roll * roll)
		)
		var first := b.vertices.size()
		for k in SIDES + 1:
			var around := TAU * k / SIDES
			var normal := side * cos(around) + across * sin(around)
			var uv := Vector2(0.625 + 0.004 * cos(around), 0.985 - 0.09 * t)
			var lit := (normal * 0.8 + Vector3.UP * 0.35).normalized()
			b.point(at + normal * thick, lit, uv, Color(lerpf(0.5, 1.0, t), 0.3 * t, tint, tint))
		if previous >= 0:
			for k in SIDES:
				b.triangle(previous + k, previous + k + 1, first + k)
				b.triangle(previous + k + 1, first + k + 1, first + k)
		previous = first
		if roll <= 0.0:
			at += forward * high * 0.82 / (STEPS * 0.4)
		else:
			# One turn and a half, tighter and tighter.
			var step := TAU * 1.5 / (STEPS * 0.6)
			at += forward * curl * lerpf(1.0, 0.25, roll) * step
			angle += step


## One frond along an arc; two leaning halves near, one flat strip further on.
static func _frond(
	b: Shapes.Builder,
	rng: RandomNumberGenerator,
	root: Vector3,
	turn: float,
	length: float,
	lift: float,
	arch: float,
	strip: int,
	rank: int,
	tone: Color
) -> void:
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var side := Vector3(-out.z, 0.0, out.x)
	var steps := 9 if rank == 0 else 4
	var half := length * (0.135 if strip != OAK_FERN else 0.27) * (1.0 if rank == 0 else 1.12)
	var bend := rng.randf_range(-0.25, 0.25)
	var roll := rng.randf_range(-0.35, 0.35)
	var at := root - Vector3.UP * 0.02
	var previous := -1
	var middle := 2 if rank == 0 else 1
	for s in steps + 1:
		var t := float(s) / steps
		var angle := lift + arch * pow(t, 1.6)
		var forward := (out * sin(angle) + Vector3.UP * cos(angle) + side * bend * t).normalized()
		var across := side.rotated(forward, roll * t)
		var normal := across.cross(forward).normalized()
		if normal.dot(Vector3.UP * 0.6 - out * 0.4) < 0.0:
			normal = -normal
		# Lit as a tuft: half its own face, half the sky.
		var lit := (normal * 0.6 + Vector3.UP * 0.55 + out * 0.15 * t).normalized()
		var shade := Color(
			lerpf(0.30, 1.0, smoothstep(0.0, 0.65, t)), 0.15 + 0.7 * t, tone.b, tone.a
		)
		var first := b.vertices.size()
		for k in middle + 1:
			var u := float(k) / middle
			var away := (u - 0.5) * 2.0
			var droop := -normal * absf(away) * half * (0.35 if rank == 0 else 0.15)
			var uv := Vector2((strip + 0.012 + 0.976 * u) * 0.25, 0.997 - 0.99 * t)
			b.point(
				at + across * away * half + droop,
				(lit + across * away * 0.3).normalized(),
				uv,
				shade
			)
		if previous >= 0:
			for k in middle:
				b.triangle(previous + k, previous + k + 1, first + k)
				b.triangle(previous + k + 1, first + k + 1, first + k)
		previous = first
		at += forward * length / steps


## A small colony of oak ferns, one three-sided frond on each bare stalk, a hand high.
static func colony(seed_value: int, rank: int, stalks: int, spread: float) -> ArrayMesh:
	var rng := _dice(seed_value)
	var b := Shapes.Builder.new()
	for index in stalks:
		if rank == 1 and index % 2 == 1:
			continue
		var turn := index * 2.399 + rng.randf_range(-0.4, 0.4)
		var far := spread * sqrt((index + 0.5) / stalks)
		var root := Vector3(cos(turn), 0.0, sin(turn)) * far
		var length := rng.randf_range(0.24, 0.42)
		var tone := Color(1.0, 1.0, rng.randf(), rng.randf())
		_frond(b, rng, root, rng.randf() * TAU, length, 0.12, 1.75, OAK_FERN, rank, tone)
	return b.commit(ArrayMesh.new())


## A young tree of a known species: wood, then leaves.
static func sapling(id: String, size: int, rank: int, seed_value: int) -> ArrayMesh:
	var recipe: Dictionary = Species.SPECIES[id].duplicate(true)
	recipe.young.merge(SAPLINGS[id][size], true)
	var scale: float = recipe.young.get("scale", 1.0)
	recipe.young.merge(
		{"trunk": (0.016 + 0.012 * size) / scale, "fork": 0.0, "stubs": 0}, true
	)
	recipe.young.merge({"twigs": 3, "leader": 4, "sweep": 0.05, "crook": 0.010}, false)
	var layer: int = recipe.leaf[0]
	recipe.cells = layer in Species.CELLS
	var mesh := Trees.grow(recipe, "young", seed_value, rank)
	return mesh if scale == 1.0 else _shrunk(mesh, scale)


## Needles may be small: a little spruce is a bigger one, seen smaller.
static func _shrunk(mesh: ArrayMesh, scale: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			vertices[i] *= scale
		arrays[Mesh.ARRAY_VERTEX] = vertices
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# --- Dead wood -----------------------------------------------------------------------------------


## A fallen trunk. `limbs`: broken limbs left on it; `shelves`: bracket fungi.
static func trunk(
	seed_value: int, long: float, thick: float, limbs: int, shelves: int
) -> ArrayMesh:
	var s := Solid.new()
	_lay_trunk(s, seed_value, long, thick, 0.0, limbs, shelves, 30)
	return s.commit()


## `raised`: height of the thick end above where it would lie (it hangs on its root plate).
static func _lay_trunk(
	s: Solid,
	seed_value: int,
	long: float,
	thick: float,
	raised: float,
	limbs: int,
	shelves: int,
	sides: int
) -> void:
	var rng := _dice(seed_value)
	var noise := _grain(seed_value, 1.0)
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var rings := int(long / 0.34) + 1
	var sway := rng.randf_range(-0.03, 0.03) * long
	for i in rings:
		var t := float(i) / (rings - 1)
		var r := thick * lerpf(1.0, 0.52, pow(t, 0.9))
		var wander := noise.get_noise_1d(t * long * 0.35) * thick * 0.7
		var y := r * 0.62 + raised * (1.0 - t)
		path.append(Vector3((t - 0.5) * long, y, sway * sin(PI * t) + wander))
		radii.append(r)
	var swell := func(i: int, angle: float) -> float:
		var x := path[i].x
		var lump := noise.get_noise_3d(cos(angle) * 0.9, sin(angle) * 0.9, x * 0.8) * 0.22
		return 1.0 + lump + noise.get_noise_3d(cos(angle) * 3.4, sin(angle) * 3.4, x * 3.1) * 0.09
	var tone := func(_i: int, angle: float) -> Color:
		# `tube` starts from the top: its underside is in the dark and damp.
		return Color(lerpf(0.42, 1.0, smoothstep(-0.75, 0.35, cos(angle))), 0.0, 0.0, 0.0)
	var start := s.vertices.size()
	var last := s.tube(path, radii, sides, swell, tone)
	_broken_end(
		s, rng, last, sides + 1, path[rings - 1], path[rings - 1] - path[rings - 2], thick * 0.9
	)
	if raised <= 0.0:
		_broken_end(s, rng, start, sides + 1, path[0], path[0] - path[1], thick * 1.3)
	for k in limbs:
		var t := lerpf(0.18, 0.95, (k + rng.randf()) / limbs)
		var at := Trees._point_on(path, t)
		var r := lerpf(radii[0], radii[rings - 1], t)
		var angle := rng.randf_range(-1.7, 1.7)
		var out := Vector3(rng.randf_range(0.2, 0.9), cos(angle), sin(angle)).normalized()
		var reach := (
			r * rng.randf_range(1.6, 3.2) + (rng.randf_range(0.2, 0.7) if k % 4 == 0 else 0.0)
		)
		_snag(s, rng, at + out * r * 0.5, out, reach, r * rng.randf_range(0.16, 0.34))
	for k in shelves:
		var t := 0.12 + 0.7 * rng.randf()
		var i := int(t * (rings - 1))
		var angle := (1.0 if k % 2 == 0 else -1.0) * rng.randf_range(0.7, 1.45)
		var out := Vector3(0.0, cos(angle), sin(angle))
		_shelf(s, rng, path[i] + out * radii[i] * 0.97, Vector3(0, 0, signf(out.z)), thick)


## A broken limb: a short crooked stem that ends in a point.
static func _snag(
	s: Solid, rng: RandomNumberGenerator, from: Vector3, out: Vector3, reach: float, thick: float
) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var way := out
	var at := from
	for i in 5:
		path.append(at)
		var girth: float = 1.35 if i == 0 else [1.0, 0.82, 0.6, 0.12][i - 1]
		radii.append(thick * girth)
		way = (way + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.16).normalized()
		at += way * reach / 4.0 * (0.25 if i == 3 else 1.25)
	var even := func(_i: int, _angle: float) -> float: return 1.0
	var bare := rng.randf_range(0.3, 1.2)
	var tone := func(_i: int, _angle: float) -> Color: return Color(0.85, 0.0, 0.5, bare)
	s.tube(path, radii, 6, even, tone)


## Torn wood at the end of a stem, whose last ring starts at vertex `first`: long splinters drawn
## from
## the ring itself, and inside them the heart, hollowed.
static func _broken_end(
	s: Solid,
	rng: RandomNumberGenerator,
	first: int,
	row: int,
	middle: Vector3,
	way: Vector3,
	tear: float
) -> void:
	var forward := way.normalized()
	var teeth := _teeth(rng, row - 1, tear)
	var rim := PackedVector3Array()
	for k in row:
		s.vertices[first + k] += forward * teeth[k % (row - 1)]
		rim.append(s.vertices[first + k])
	var start := s.vertices.size()
	for ring in 4:
		var t := float(ring) / 3.0
		for k in row:
			var out := rim[k] - middle
			var deep := out.dot(forward)
			var flat := out - forward * deep
			var inside := [0.93, 0.78, 0.45, 0.0][ring] as float
			var down: float = [0.72, 0.30, -0.25, -0.4][ring]
			var at := (
				middle + flat * inside + forward * (deep * maxf(down, 0.0) + tear * minf(down, 0.0))
			)
			var uv := Vector2(float(k) / (row - 1), t * 0.4)
			var shade := lerpf(0.95, 0.35, t)
			var along := (flat.cross(forward)).normalized()
			s.point(
				at,
				(forward - flat.normalized() * 0.5).normalized(),
				along,
				uv,
				Color(shade, 1, 0, 0)
			)
		var here := s.vertices.size() - row
		s.join(first if ring == 0 else here - row, here, row)
	s.smooth(start, row)


## Heights of the splinters around a break: a few long blades, steep on one side.
static func _teeth(rng: RandomNumberGenerator, count: int, tear: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var slant := rng.randf() * TAU
	for k in count:
		out[k] = tear * (0.28 + 0.28 * cos(TAU * k / count + slant)) * rng.randf_range(0.8, 1.2)
	for blade in 9:
		var at := rng.randi_range(0, count - 1)
		var high := tear * rng.randf_range(0.15, 0.85)
		var wide := rng.randi_range(0, 2)
		for k in wide + 1:
			out[(at + k) % count] += high * (1.0 - float(k) / (wide + 1))
	for k in count:
		out[k] += tear * 0.16 * rng.randf()
	return out


## A bracket fungus: half a disc, thick at the wood, `out` level.
static func _shelf(
	s: Solid, rng: RandomNumberGenerator, at: Vector3, out: Vector3, thick: float
) -> void:
	var size := clampf(thick * rng.randf_range(0.22, 0.5), 0.045, 0.16)
	var side := Vector3.UP.cross(out).normalized()
	var start := s.vertices.size()
	var row := 9
	for face in 2:
		var first := s.vertices.size()
		var up := Vector3.UP if face == 0 else Vector3.DOWN
		for ring in 3:
			var t := ring / 2.0
			for k in row:
				var angle := PI * k / (row - 1) - PI * 0.5
				var wave := 1.0 + 0.09 * sin(k * 2.3 + at.x * 9.0)
				var flat := (out * cos(angle) * 0.8 + side * sin(angle)) * size * t * wave
				var high := (0.30 if face == 0 else -0.28) * size * (1.0 - t * t)
				var spot := at + flat - out * size * 0.18 + Vector3.UP * high
				s.point(spot, up, side, Vector2(t, k), Color.WHITE, Vector2(FUNGUS, t))
			if ring > 0:
				s.join(first + (ring - 1) * row, first + ring * row, row)
	s.smooth(start)


## What stays of a tree snapped by the wind: a flared foot, a torn and hollow top.
static func stump(seed_value: int, high: float, thick: float, shelves: int) -> ArrayMesh:
	var s := Solid.new()
	var rng := _dice(seed_value)
	var noise := _grain(seed_value, 1.0)
	var sides := 34
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var lean := Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
	var rings := 15
	for i in rings:
		var t := float(i) / (rings - 1)
		var y := lerpf(-0.32, high, pow(t, 1.15))
		path.append(lean * maxf(y, 0.0) + Vector3.UP * y)
		radii.append(thick * lerpf(1.0, 0.86, t))
	var turns := PackedFloat32Array()
	var count := rng.randi_range(5, 7)
	for k in count:
		turns.append(TAU * (k + rng.randf_range(-0.3, 0.3)) / count)
	var swell := func(i: int, angle: float) -> float:
		var y := path[i].y
		var near := minf(exp(-maxf(y, -0.1) / (thick * 0.75)), 1.25)
		var lobe := 0.0
		for turn in turns:
			lobe = maxf(lobe, pow(maxf(cos(angle - turn), 0.0), 9.0))
		var lump := noise.get_noise_3d(cos(angle) * 1.5, sin(angle) * 1.5, y * 1.2) * 0.22
		return 1.0 + near * (0.16 + 0.75 * lobe) + lump
	var tone := func(i: int, _angle: float) -> Color:
		var y := path[i].y
		return Color(
			lerpf(0.5, 1.0, smoothstep(-0.05, 0.35, y)),
			0.0,
			0.0,
			smoothstep(0.55, 1.0, y / high) * 0.5
		)
	var last := s.tube(path, radii, sides, swell, tone)
	_broken_end(
		s, rng, last, sides + 1, path[rings - 1], path[rings - 1] - path[rings - 2], high * 0.42
	)
	# The same frame as `tube`, whose side starts along z for an upright stem.
	for turn in turns:
		if rng.randf() < 0.75:
			var up := Vector3.UP.cross(Vector3.UP.cross(Vector3.FORWARD))
			var out := (Vector3.UP.cross(Vector3.FORWARD) * cos(turn) + up * sin(turn)).normalized()
			_root(
				s,
				rng,
				out * thick * 1.15 + Vector3.UP * 0.05,
				out,
				rng.randf_range(0.5, 1.1),
				thick * 0.24
			)
	for k in shelves:
		var turn := turns[0] + 0.5 + rng.randf_range(-0.6, 0.6)
		var y := high * rng.randf_range(0.25, 0.75)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		_shelf(s, rng, lean * y + out * thick * 0.93 + Vector3.UP * y, out, thick)
	return s.commit()


## A root that leaves the foot, creeps and dives.
static func _root(
	s: Solid, rng: RandomNumberGenerator, from: Vector3, out: Vector3, reach: float, thick: float
) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var bend := rng.randf_range(-0.5, 0.5)
	for i in 7:
		var t := i / 6.0
		var way := out.rotated(Vector3.UP, bend * t)
		path.append(
			from + way * reach * t + Vector3.UP * (-0.02 - 0.20 * t * t + 0.02 * sin(t * 9.0))
		)
		radii.append(thick * (1.0 - 0.62 * t))
	var even := func(_i: int, _angle: float) -> float: return 1.0
	var tone := func(i: int, _angle: float) -> Color: return Color(0.9 - 0.07 * i, 0.0, 0.2, 0.0)
	s.tube(path, radii, 8, even, tone)


## A tree thrown whole: its trunk, held off the ground at one end by the plate of roots and earth.
static func uprooted(seed_value: int, long: float, thick: float) -> ArrayMesh:
	var s := Solid.new()
	var rng := _dice(seed_value + 7)
	var noise := _grain(seed_value, 1.0)
	var wide := thick * rng.randf_range(4.6, 5.4)
	var center := Vector3(-long * 0.5, wide * 0.48, 0.0)
	_lay_trunk(s, seed_value, long, thick, wide * 0.48 - thick * 0.62, 7, 0, 26)
	# Two lumpy faces of earth with one rim.
	var row := 49
	for face in 2:
		var start := s.vertices.size()
		var way := Vector3.LEFT if face == 0 else Vector3.RIGHT
		for ring in 13:
			# Tight at the rim, where the earth turns over.
			var t := sin(ring / 12.0 * PI * 0.5)
			for k in row:
				var angle := TAU * (k % (row - 1)) / (row - 1)
				var out := Vector3(0.0, sin(angle), cos(angle))
				var torn := 1.0 + noise.get_noise_2d(out.y * 0.8, out.z * 0.8) * 0.45
				torn += noise.get_noise_2d(out.y * 2.3, out.z * 2.3) * 0.22 * t
				if out.y < 0.0:
					# Its foot stays in the hole it left.
					torn = lerpf(torn, maxf(torn, 1.12), smoothstep(0.0, 0.5, -out.y))
				var spot := center + out * wide * t * torn
				var bump := noise.get_noise_3d(spot.y * 1.2, spot.z * 1.2, 0.0) * 0.5
				bump += noise.get_noise_3d(spot.y * 2.9, spot.z * 2.9, face * 5.0) * 0.32
				var fat := (
					(0.30 if face == 0 else 0.55) * thick * 2.4 * sqrt(maxf(1.0 - t * t, 0.0))
				)
				spot += way * (fat + bump * wide * 0.42 * (1.0 - pow(t, 6.0)))
				var shade := lerpf(0.55, 1.0, smoothstep(-0.2, wide * 0.7, spot.y))
				var uv := Vector2(spot.z, spot.y)
				s.point(spot, way, out, uv, Color(shade, 0, 0, 0), Vector2(EARTH, 0))
			if ring > 0:
				s.join(s.vertices.size() - 2 * row, s.vertices.size() - row, row)
		s.smooth(start, row)
	for k in 40:
		var angle := TAU * (k + rng.randf_range(-0.4, 0.4)) / 40.0
		var out := Vector3(0.0, sin(angle), cos(angle))
		_torn_root(s, rng, center, out, wide, thick * (0.05 + 0.26 * pow(rng.randf(), 2.5)))
	return s.commit()


## A root of the plate: from its heart to beyond its rim, on the side that faced down.
static func _torn_root(
	s: Solid, rng: RandomNumberGenerator, center: Vector3, out: Vector3, wide: float, thick: float
) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var side := Vector3.RIGHT.cross(out)
	var bend := rng.randf_range(-0.5, 0.5)
	var far := wide * rng.randf_range(0.7, 1.3)
	var lift := rng.randf_range(0.0, 0.55)
	for i in 9:
		var t := i / 8.0
		var spot := center + out * far * lerpf(0.12, 1.0, t) + side * bend * far * t * t
		spot += side * sin(t * 11.0 + bend * 9.0) * 0.05 * wide
		spot.x += cos(t * 9.0 + bend * 23.0) * 0.04 * wide
		spot.x -= wide * (0.20 - 0.08 * t + lift * t * t * 0.6)
		spot.y -= maxf(t - 0.7, 0.0) * wide * 0.3
		path.append(spot)
		radii.append(maxf(thick * pow(1.0 - t, 0.8), 0.005))
	var even := func(_i: int, _angle: float) -> float: return 1.0
	var tone := func(i: int, _angle: float) -> Color: return Color(0.55 + 0.05 * i, 0.5, 0.35, 0.25)
	s.tube(path, radii, 7, even, tone)


## A branch on the ground, crooked, with its side twigs pressed flat by its own weight.
static func branch(seed_value: int, long: float, thick: float, twigs: int) -> ArrayMesh:
	var s := Solid.new()
	_lay_branch(s, _dice(seed_value), Vector3(-long * 0.5, 0.0, 0.0), 0.0, long, thick, twigs, 7)
	return s.commit()


## A scatter of dry twigs, as fall all year under spruces.
static func litter(seed_value: int, count: int, spread: float) -> ArrayMesh:
	var s := Solid.new()
	var rng := _dice(seed_value)
	for k in count:
		var turn := k * 2.399 + rng.randf()
		var from := Vector3(cos(turn), 0.0, sin(turn)) * spread * sqrt(float(k) / count)
		_lay_branch(s, rng, from, rng.randf() * TAU, rng.randf_range(0.3, 0.75), 0.006, 4, 4)
	return s.commit()


static func _lay_branch(
	s: Solid,
	rng: RandomNumberGenerator,
	from: Vector3,
	turn: float,
	long: float,
	thick: float,
	twigs: int,
	sides: int
) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var at := from
	var way := turn
	var steps := 9 if sides > 4 else 5
	for i in steps + 1:
		var t := float(i) / steps
		path.append(
			at + Vector3.UP * (thick * 0.55 + 0.05 * long * sin(PI * t) * rng.randf_range(0.2, 0.9))
		)
		radii.append(maxf(thick * (1.0 - 0.8 * t), 0.0025))
		way += rng.randfn() * 0.17
		at += Vector3(cos(way), 0.0, sin(way)) * long / steps
	var even := func(_i: int, _angle: float) -> float: return 1.0
	var bare := rng.randf_range(0.0, 0.8)
	var tone := func(_i: int, _angle: float) -> Color: return Color(0.9, 0.0, 0.6, bare)
	s.tube(path, radii, sides, even, tone)
	for k in twigs:
		var t := lerpf(0.22, 0.92, (k + rng.randf()) / twigs)
		var on := Trees._point_on(path, t)
		var hand := 1.0 if k % 2 == 0 else -1.0
		var i := mini(int(t * steps), steps - 1)
		var ahead := path[i + 1] - path[i]
		var aim := atan2(ahead.z, ahead.x) + hand * rng.randf_range(0.5, 1.0)
		var reach := long * rng.randf_range(0.18, 0.42) * (1.15 - 0.6 * t)
		var fine := maxf(thick * (1.0 - 0.8 * t) * 0.55, 0.0025)
		var rise := rng.randf_range(0.0, 0.32)
		var stem := PackedVector3Array([on])
		var girths := PackedFloat32Array([fine])
		for j in 3:
			aim += rng.randfn() * 0.2
			var step := Vector3(cos(aim), rise * (1.0 - 0.6 * j), sin(aim)) * reach / 3.0
			stem.append(stem[j] + step)
			girths.append(maxf(fine * (0.75 - 0.25 * j), 0.0018))
		s.tube(stem, girths, 4 if sides > 4 else 3, even, tone)
		if sides > 4:
			for j in 2:
				var tip := aim + (0.7 if j == 0 else -0.8) * hand
				var end := stem[1 + j] + Vector3(cos(tip), 0.15, sin(tip)) * reach * 0.4
				var thin := PackedFloat32Array([girths[1 + j] * 0.7, 0.0018])
				s.tube(PackedVector3Array([stem[1 + j], end]), thin, 3, even, tone)
