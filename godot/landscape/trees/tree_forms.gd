extends RefCounted
## Tree and shrub growth: trunk, limbs, twigs and cut-out sprig cards, from a recipe of `species.gd`.
## Pure geometry, no resources loaded: safe to call from a thread. Same (recipe, variant) = same tree
## at both ranks: rank 1 keeps one card out of a few, bigger, and only the thick wood.
## What comes out of a recipe or an array gets a type before any sum or test: several threads grow trees at once
## (docs/technique/gdscript-et-fils.md).
## Wood vertex colour: r shade, g blend towards the second bark layer, b fine wood, a 1 = dead wood.
## Leaf vertex colour (as `Shapes.tree`): r depth in the crown, g suppleness, b draw, a phase.

const Shapes := preload("../shapes.gd")

const BUDGET := [14000, 1400]
const SHRUB_BUDGET := [2200, 300]
## Cards rank 1 stands for when it only thins rank 0 out (it enlarges the ones it keeps).
const WHOLE := [1350, 300]
## Heights (m) of the rings added to the foot of a near trunk, between those of `_trunk`.
const FOOT_RINGS := [0.035, 0.08, 0.23, 0.48]
## Roots drawn one by one, by bark (the others: round lobes, `Wood.tube`). Lengths are counted in trunk radii
## (`high`: how far up the ridge climbs, `skirt`: where the root starts to run along the soil), widths in radians.
## `crest`: 1 a blade, 2 a round back. `tip`: share of its width a root loses at its tip. `small`, `big`:
## strength of the shortest and longest root. `twist`: how far it turns on its way down. `gather`: sides of the
## trunk drawn towards the ridges. `near`, `far`: sides of the close and of the simple trunk.
const ROOT_FORMS := {
	"beech": {
		"high": 1.9, "width": 0.30, "crest": 2.0, "hollow": 0.24, "run": 0.9, "skirt": 0.8, "tip": 0.45,
		"small": 0.3, "big": 1.4, "twist": 0.8, "gather": 1.0, "near": 40, "far": 12,
	},
	"spruce": {
		"high": 0.6, "width": 0.36, "crest": 1.8, "hollow": 0.08, "run": 1.6, "skirt": 0.7, "tip": 0.45,
		"small": 0.5, "big": 1.15, "twist": 0.5, "gather": 0.8, "near": 32, "far": 8,
	},
}


class Wood:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	## Tube with bark coordinates: u goes around (whole number of tiles), v up in tiles of 1.6 m.
	## `roots`: directions of the root swellings of a trunk, part of its own skin: they run into the ground.
	func tube(path: PackedVector3Array, radii: PackedFloat32Array, sides: int, paint: Callable, fine: float, flute := 0.0, roots := PackedVector3Array(), stout := 0.0, form := {}) -> void:
		var side := Vector3.RIGHT
		var reps := maxf(roundf(TAU * radii[mini(1, radii.size() - 1)] / 0.8), 1.0)
		var run := 0.0
		var previous := -1
		var start := vertices.size()
		var thick := radii[0]
		for i in path.size():
			if path[i].y < 0.7:
				thick = radii[i]
		var turns := _turns(sides, roots, form)
		for i in path.size():
			var forward := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			side = side - forward * side.dot(forward)
			if side.length_squared() < 0.01:
				side = forward.cross(Vector3.FORWARD)
			side = side.normalized()
			var up := forward.cross(side)
			if i > 0:
				run += path[i].distance_to(path[i - 1])
			var first := vertices.size()
			var tone: Color = paint.call(path[i])
			for k in sides + 1:
				var angle := turns[k]
				var normal := side * cos(angle) + up * sin(angle)
				var swell := 1.0 + flute * sin(angle * 5.0 + path[i].y * 0.7) * sin(angle * 3.0 - path[i].y * 1.9)
				if not form.is_empty():
					var low := maxf(path[i].y, 0.06)
					var bearing := atan2(normal.z, normal.x)
					var ridge := _ridge(bearing, low, thick, roots, stout, form)
					if sides < 24:
						# The simple trunk casts the shadow of the close one: it never bridges a hollow.
						var half := PI / sides
						ridge = minf(ridge, 0.5 * (_ridge(bearing - half, low, thick, roots, stout, form)
								+ _ridge(bearing + half, low, thick, roots, stout, form)))
					swell += ridge
				elif not roots.is_empty():
					# At the ground the widening stops: the tip of a root bends down and dives, it is not laid flat.
					var low := maxf(path[i].y, 0.06)
					var near := exp(-low / (thick * 1.3))
					var lobe := 0.0
					for root in roots:
						# Its length weighs on its size, not on its width: raised to the 14th, it wiped out most roots.
						lobe = maxf(lobe, pow(maxf(normal.dot(root.normalized()), 0.0), 14.0) * root.length_squared())
					# Between two roots the skin draws back: the ground never cuts a plain round cone.
					var hollow := near * (1.0 - minf(lobe, 1.0)) * (0.10 + 0.05 * sin(angle * 7.0 + thick * 40.0))
					swell += near * (0.6 + 0.4 * near) * stout * lobe - hollow
					# Over the last hand above the ground the skin lies down: roots run out along the soil.
					var skirt := pow(maxf(1.0 - low / (thick * 0.9), 0.0), 2.0)
					swell += skirt * stout * (0.6 * lobe + 0.12)
					# Knots of two or three centimetres: the line of contact is never one smooth curve.
					swell += skirt * (0.05 * sin(angle * 11.0 + thick * 90.0) + 0.04 * sin(angle * 13.0 - thick * 57.0))
				vertices.append(path[i] + normal * radii[i] * swell)
				normals.append(normal)
				var around := up * cos(angle) - side * sin(angle)
				tangents.append_array([around.x, around.y, around.z, 1.0])
				uvs.append(Vector2(angle / TAU * reps, -run / 1.6))
				colors.append(Color(tone.r, tone.g, fine, tone.a))
			if previous >= 0:
				for k in sides:
					_triangle(previous + k, previous + k + 1, first + k)
					_triangle(previous + k + 1, first + k + 1, first + k)
			previous = first
		if not roots.is_empty():
			_round(start, path.size(), sides + 1)

	## Swelling of the skin towards `bearing`, `low` metres above the ground, for a bark of ROOT_FORMS: each
	## root is a ridge coming down from the stem, with its own strength, width and turn. No draw is made.
	static func _ridge(bearing: float, low: float, thick: float, roots: PackedVector3Array, stout: float, form: Dictionary) -> float:
		var high: float = form.high
		var lying: float = form.skirt
		var width: float = form.width
		var tip: float = form.tip
		var twist: float = form.twist
		var carved: float = form.hollow
		var far: float = form.run
		var near := exp(-low / (thick * high))
		var skirt := pow(maxf(1.0 - low / (thick * lying), 0.0), 2.0)
		var lobe := 0.0
		for root in roots:
			var at := atan2(root.z, root.x)
			var size := lerpf(form.small, form.big, clampf((root.length() - 0.65) / 0.45, 0.0, 1.0))
			var wide := width * (0.75 + 0.6 * fposmod(at * 3.77, 1.0)) * (1.0 - tip * skirt)
			at += (fposmod(at * 7.31, 1.0) - 0.5) * twist * near
			lobe = maxf(lobe, size * exp(-pow(absf(angle_difference(at, bearing)) / wide, form.crest)))
		var knots := 0.03 * sin(bearing * 11.0 + thick * 90.0) + 0.025 * sin(bearing * 13.0 - thick * 57.0)
		return (near * ((0.6 + 0.4 * near) * stout * lobe - (1.0 - minf(lobe, 1.0)) * carved)
				+ skirt * (stout * far * lobe + knots))

	## Angles of the sides of a tube. Evenly spread, or drawn towards the roots: a ridge keeps its edge at no cost.
	static func _turns(sides: int, roots: PackedVector3Array, form: Dictionary) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		if form.is_empty() or sides < 24:
			for k in sides + 1:
				out.append(TAU * k / sides)
			return out
		var steps := 360
		var gather: float = form.gather
		var sums := PackedFloat64Array([0.0])
		for i in steps:
			var weight := 1.0
			for root in roots:
				# `up` is -z on an upright trunk: the angles of the tube turn against the bearings.
				var off := angle_difference(-atan2(root.z, root.x), TAU * (i + 0.5) / steps) / 0.22
				weight += gather * exp(-off * off)
			sums.append(sums[i] + weight)
		var i := 0
		for k in sides:
			var goal := sums[steps] * k / sides
			while sums[i + 1] <= goal:
				i += 1
			out.append(TAU * (i + (goal - sums[i]) / (sums[i + 1] - sums[i])) / steps)
		out.append(TAU)
		return out

	## Normals of a swollen trunk, from its own shape.
	func _round(start: int, rings: int, row: int) -> void:
		for i in rings:
			var low := maxi(i - 1, 0)
			var high := mini(i + 1, rings - 1)
			for k in row:
				var before := vertices[start + i * row + posmod(k - 1, row - 1)]
				var after := vertices[start + i * row + posmod(k + 1, row - 1)]
				var rise := vertices[start + high * row + k] - vertices[start + low * row + k]
				var normal := rise.cross(after - before).normalized()
				var at := start + i * row + k
				normals[at] = normal if normal.dot(normals[at]) > 0.0 else -normal
		# The bark runs along the skin of the roots, not along the axis. From the top down: above, nothing moves.
		for i in range(rings - 2, -1, -1):
			for k in row:
				var at := start + i * row + k
				if vertices[at].y < 1.5:
					uvs[at].y = uvs[at + row].y + vertices[at].distance_to(vertices[at + row]) / 1.6

	func _triangle(a: int, b: int, c: int) -> void:
		var face := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])

	func commit(mesh: ArrayMesh, kept: Array) -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		kept.append(arrays)


## Everything collected while growing, before it is turned into triangles for one rank.
class Plant:
	var rng := RandomNumberGenerator.new()
	var tubes: Array = [] # [path, radii, weight (thickness), fine]
	var cards: Array = [] # [base, way, up, size, narrow, phase, tone]
	var tips: Array = [] # cards that hold the silhouette: always kept
	var far: Array = [] # whole boughs for rank 1; empty: rank 1 thins `cards` out
	var roots := PackedVector3Array() # directions of the root swellings
	var heap: Array = [] # [middle, radius] of the bunch being grown: it is lit and shaded as one mass
	var mood := -1.0 # tint draw shared by a bunch; negative: one draw per card


static func grow(recipe: Dictionary, port: String, seed_value: int, rank: int, kept: Array = []) -> ArrayMesh:
	var plant := Plant.new()
	plant.rng.seed = seed_value
	var r: Dictionary = recipe.duplicate()
	r.merge(recipe.get(port, {}), true)
	var shrub: bool = r.get("shrub", false)
	if shrub:
		_shrub(plant, r)
	else:
		_tree(plant, r, port)
	return _build(plant, r, port, rank, SHRUB_BUDGET[rank] if shrub else BUDGET[rank], kept)


## Reach of the limbs along the crown (u: 0 at the crown base, 1 at the top).
static func _profile(shape: String, u: float) -> float:
	match shape:
		"cone":
			return pow(1.0 - u, 0.72) * 0.95 + 0.05
		"pine":
			return 0.55 + 0.45 * sin(PI * clampf(u * 0.85 + 0.05, 0.0, 1.0)) - 0.35 * u * u * u
		"birch":
			return 0.35 + 0.65 * sin(PI * clampf(u * 0.75 + 0.12, 0.0, 1.0))
		"dome":
			return sqrt(maxf(1.0 - pow((u - 0.35) / 0.68, 2.0), 0.03))
		"ball":
			return sqrt(maxf(1.0 - pow((u - 0.42) / 0.62, 2.0), 0.02))
		"cloud":
			return 0.5 + 0.5 * sin(PI * clampf(u * 0.8 + 0.1, 0.0, 1.0))
	return 1.0


static func _point_on(path: PackedVector3Array, t: float) -> Vector3:
	var at := clampf(t, 0.0, 0.999) * (path.size() - 1)
	var i := int(at)
	return path[i].lerp(path[i + 1], at - i)


## [point, radius] of a rising axis at a height.
static func _at_height(axis: Array, high: float) -> Array:
	var path: PackedVector3Array = axis[0]
	var radii: PackedFloat32Array = axis[1]
	for i in range(1, path.size()):
		if path[i].y >= high or i == path.size() - 1:
			var k := clampf((high - path[i - 1].y) / maxf(path[i].y - path[i - 1].y, 0.001), 0.0, 1.0)
			return [path[i - 1].lerp(path[i], k), lerpf(radii[i - 1], radii[i], k)]
	return [path[0], radii[0]]


## Cuts the trunk at `high` and splits it into leaders that rise to the top of the crown, each with
## its share of the wood. Returns [[path, radii, way out], ...], the trunk first.
static func _fork(p: Plant, r: Dictionary, trunk: Array, high: float, tall: float) -> Array:
	var rng := p.rng
	var path: PackedVector3Array = trunk[0]
	var radii: PackedFloat32Array = trunk[1]
	var knot: Array = _at_height(trunk, high)
	var low := PackedVector3Array()
	var low_radii := PackedFloat32Array()
	for i in path.size():
		if path[i].y < high - 0.1:
			low.append(path[i])
			low_radii.append(radii[i])
	var girth: float = knot[1]
	var split: Vector3 = knot[0]
	var spread: float = r.spread
	var open: float = r.get("open", 0.4)
	low.append_array([split, split + Vector3.UP * girth * 0.9])
	low_radii.append_array([girth, girth * 0.3])
	var axes: Array = [[low, low_radii, Vector3.ZERO]]
	var count: int = r.get("leaders", 3)
	var turn := rng.randf() * TAU
	for n in count:
		var around := turn + TAU * n / count + rng.randf_range(-0.4, 0.4)
		var way := Vector3(cos(around), 0.0, sin(around))
		var out := spread * open * (0.45 if n == 0 else rng.randf_range(0.8, 1.25))
		var from := split - Vector3.UP * girth * 1.4
		var top := tall * (rng.randf_range(0.93, 0.98) if n == 0 else rng.randf_range(0.84, 0.97)) - from.y
		var thick := girth * (0.8 if n == 0 else rng.randf_range(0.5, 0.68))
		var rise := PackedVector3Array()
		var rise_radii := PackedFloat32Array()
		var shake := Vector3.ZERO
		for i in 8:
			var t := i / 7.0
			if i > 1:
				shake += Vector3(rng.randfn(), 0.0, rng.randfn()) * float(r.get("crook", 0.006)) * tall * 1.5
			rise.append(from + way * out * sin(t * 1.4) + Vector3.UP * top * t + shake)
			rise_radii.append(maxf(thick * pow(1.0 - t, 0.85), 0.012))
		axes.append([rise, rise_radii, way * (0.0 if n == 0 else 1.0)])
	return axes


## Trunk from the ground to `tall`; `lean` shifts it, `sweep` bends it, `crook` shakes it.
static func _trunk(p: Plant, r: Dictionary, base: Vector3, toward: Vector3, tall: float, radius: float, steps: int) -> Array:
	var rng := p.rng
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var drift := Vector3.ZERO
	var turn := rng.randf() * TAU
	var bend := Vector3(cos(turn), 0.0, sin(turn)) * float(r.get("sweep", 0.03)) * tall
	# Rings are tight near the ground, where the foot flares and where one looks from.
	var marks := PackedFloat32Array([0.0, 0.0, 0.14 / tall, 0.34 / tall, 0.66 / tall])
	for i in range(1, steps + 1):
		var t := pow(float(i) / steps, 1.35)
		if t * tall > 0.9:
			marks.append(t)
	var shake: float = r.get("crook", 0.006)
	for i in marks.size():
		var t := marks[i]
		var crook := shake * tall
		if i > 4:
			drift += Vector3(rng.randfn(), 0.0, rng.randfn()) * crook
		var at := base + Vector3(toward.x, 0.0, toward.z) * t * tall + Vector3.UP * (t * tall) + drift * t + bend * sin(PI * t * 0.9)
		if i == 0:
			at.y -= 0.35
		path.append(at)
		var h := t * tall if i > 0 else -0.35
		var taper := pow(maxf(1.0 - t * 0.93, 0.0), 0.8) / pow(maxf(1.0 - 0.93 / tall, 0.2), 0.8)
		var flare := 1.0 + float(r.get("flare", 0.55)) * minf(exp(-h / (radius * 1.5)), 1.0)
		radii.append(maxf(radius * taper * flare, 0.012))
	return [path, radii]


## Rings added where the roots leave the trunk. No draw is made: the tree above does not change.
static func _finer_foot(path: PackedVector3Array, radii: PackedFloat32Array) -> Array:
	var out := path.duplicate()
	var out_radii := radii.duplicate()
	for high: float in FOOT_RINGS:
		for i in range(1, out.size()):
			if out[i].y > high:
				var k := (high - out[i - 1].y) / (out[i].y - out[i - 1].y)
				out.insert(i, out[i - 1].lerp(out[i], k))
				out_radii.insert(i, lerpf(out_radii[i - 1], out_radii[i], k))
				break
	return [out, out_radii]


static func _roots(p: Plant, count: int) -> void:
	var start := p.rng.randf() * TAU
	for i in count:
		var turn := start + TAU * i / count + p.rng.randf_range(-0.4, 0.4)
		p.roots.append(Vector3(cos(turn), 0.0, sin(turn)) * p.rng.randf_range(0.65, 1.1))


static func _tree(p: Plant, r: Dictionary, port: String) -> void:
	var rng := p.rng
	var dead := port == "dead"
	var full: float = r.tall
	var tall := full * rng.randf_range(0.94, 1.06)
	var radius: float = r.trunk
	var first: float = r.first
	var spread: float = r.spread
	var stems: int = r.get("stems", 1)
	var shape: String = r.shape
	var style: String = r.style
	var stout: float = r.get("limb", 0.42)
	var crown := Vector3(0.0, tall * lerpf(first, 1.0, 0.45), 0.0)
	var girth := Vector3(spread, tall * (1.0 - first) * 0.55, spread)
	# Light comes from above: inside a closed wood the foot of a crown is dark.
	r["day"] = Vector3(first * tall, tall, 0.42 if port == "forest" else 0.7)
	for stem in stems:
		var toward := Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)) * float(r.get("lean", 0.015))
		var base := Vector3.ZERO
		if stems > 1:
			var around := TAU * stem / stems + rng.randf()
			toward += Vector3(cos(around), 0.0, sin(around)) * 0.28
			base = Vector3(cos(around), 0.0, sin(around)) * radius * 0.6
		var top := tall * (rng.randf_range(0.6, 0.8) if dead else 1.0)
		var trunk := _trunk(p, r, base, toward, top, radius * (1.0 if stems == 1 else 0.75), 18)
		var fork: float = 0.0 if dead else r.get("fork", 0.0)
		var axes: Array = [[trunk[0], trunk[1], Vector3.ZERO]]
		if fork > 0.0:
			axes = _fork(p, r, trunk, tall * fork * rng.randf_range(0.88, 1.12), tall)
		for index in axes.size():
			p.tubes.append([axes[index][0], axes[index][1], 10.0 if index == 0 else 5.0, 0.0])
		var stem_path: PackedVector3Array = axes[0][0]
		var knot := stem_path[stem_path.size() - 1].y
		var limbs: int = maxi(int(r.limbs) / stems, 3)
		if dead:
			limbs = limbs / 3
		var turn := rng.randf() * TAU
		var whorl: int = r.get("whorl", 1)
		var tier := 1.0
		for index in limbs:
			var u := clampf((index + rng.randf() * 0.8) / limbs, 0.0, 0.999)
			if whorl > 1:
				# One whorl a year: tiers with a gap between them, of unequal reach.
				if index % whorl == 0:
					tier = rng.randf_range(0.76, 1.14)
				u = clampf((index / whorl + 0.5 + rng.randf_range(-0.36, 0.36)) / ceilf(float(limbs) / whorl), 0.0, 0.999)
			var h := lerpf(first, 0.975, u) * tall
			var axis: Array = axes[0]
			if axes.size() > 1 and h > knot * 0.97:
				axis = axes[1 + index % (axes.size() - 1)]
			var line: PackedVector3Array = axis[0]
			var aside: Vector3 = axis[2]
			var spot := _at_height(axis, minf(h, line[line.size() - 1].y * 0.97))
			var from: Vector3 = spot[0]
			turn += TAU / whorl + rng.randf_range(-0.4, 0.4) if whorl > 1 else 2.399 + rng.randf_range(-0.5, 0.5)
			if aside != Vector3.ZERO:
				turn = atan2(aside.z, aside.x) + rng.randfn() * 1.1
			var reach := spread * _profile(shape, u) * rng.randf_range(0.72, 1.12) * tier
			if axes.size() > 1:
				# A leader already stands on its own side of the crown.
				reach = maxf(reach - from.x * cos(turn) - from.z * sin(turn), reach * 0.35)
			var rise: float = lerpf(r.rise.x, r.rise.y, pow(u, r.get("rise_power", 1.0))) + rng.randf_range(-0.12, 0.12)
			var thick := radius * (1.0 - 0.75 * h / tall) * stout * clampf(reach / spread + 0.25, 0.3, 1.0)
			thick = minf(thick, float(spot[1]) * 0.8)
			_limb(p, r, from, turn, rise, reach, maxf(thick, 0.015), u, crown, girth, dead)
		# Leader: the very top, so the silhouette ends in a spire or a rounded head.
		p.heap = []
		p.mood = rng.randf()
		if not dead and style == "spray":
			# A spire: the bare-looking shoot of the year, and two small crowns of twigs under it.
			var tip := stem_path[stem_path.size() - 1]
			for k in 3:
				var out := Vector3(cos(k * 1.047), 0.0, sin(k * 1.047))
				_card(p, tip - Vector3.UP * 0.35, Vector3.UP, out, 0.85, r, crown, girth, true, 0.42)
			for k in 9:
				var around := k * 2.399
				var way := Vector3(cos(around), 0.75, sin(around)).normalized()
				var at := tip - Vector3.UP * (0.12 + 0.1 * k)
				_card(p, at, way, Vector3.UP, 0.28 + 0.05 * k, r, crown, girth, true)
			p.far.append_array(p.tips)
		elif not dead:
			for axis: Array in (axes.slice(1) if axes.size() > 1 else axes):
				var line: PackedVector3Array = axis[0]
				var tip := line[line.size() - 1]
				var size: float = r.card
				if r.has("far"):
					p.heap = [tip - Vector3.UP * size * 0.4, size * 1.1]
					_mass(p, r, p.heap[0], float(r.far) * 0.8, Vector3.UP, 2, crown, girth)
				for k in int(r.get("leader", 7)):
					var around := k * 2.399
					var way := Vector3(cos(around) * 0.45, 1.0 if k < 2 else 0.45, sin(around) * 0.45).normalized()
					var at := tip - Vector3.UP * size * (0.75 + 0.13 * k)
					_card(p, at, way, Vector3(cos(around + 1.57), 0.0, sin(around + 1.57)), size * (0.75 + 0.04 * k), r, crown, girth, true)
		# Dead snags on the bare part of the trunk.
		for k in int(r.get("stubs", 0)):
			var h := rng.randf_range(0.05, maxf(first, 0.3)) * tall
			var from: Vector3 = _at_height(axes[0], h)[0]
			var around := rng.randf() * TAU
			var out := Vector3(cos(around), rng.randf_range(-0.25, 0.25), sin(around)).normalized()
			var reach := rng.randf_range(0.25, 0.9) * (1.6 if rng.randf() < 0.2 else 1.0)
			p.tubes.append([PackedVector3Array([from, from + out * reach * 0.6, from + out * reach + Vector3.DOWN * reach * 0.18]),
					PackedFloat32Array([radius * 0.14, radius * 0.08, 0.006]), 0.02, 0.7])
	if port != "young":
		_roots(p, int(r.get("roots", 5)))


static func _limb(p: Plant, r: Dictionary, from: Vector3, turn: float, rise: float, reach: float, thick: float, u: float, crown: Vector3, girth: Vector3, dead: bool) -> void:
	var rng := p.rng
	var way := Vector3(cos(turn) * cos(rise), sin(rise), sin(turn) * cos(rise))
	var path := PackedVector3Array([from])
	var radii := PackedFloat32Array([thick])
	var at := from
	var steps := 5
	var broken := dead and rng.randf() < 0.55
	var length := reach * (rng.randf_range(0.2, 0.55) if broken else 1.0)
	var zig: float = r.get("zig", 0.12)
	for i in steps:
		var curl: float = r.get("curl", 0.1)
		if i >= 3:
			curl = r.get("tip_curl", curl)
		way = (way + Vector3.UP * curl + Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()) * zig).normalized()
		at += way * length / steps
		path.append(at)
		radii.append(maxf(thick * (1.0 - float(i + 1) / (steps + (0.0 if broken else 0.3))), 0.006))
	p.tubes.append([path, radii, thick, 0.35])
	var style: String = r.style
	var size: float = r.card
	if dead:
		for i in range(1, steps):
			if rng.randf() < 0.5:
				var side := Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()).normalized()
				p.tubes.append([PackedVector3Array([path[i], path[i] + side * reach * 0.22]), PackedFloat32Array([radii[i] * 0.55, 0.004]), 0.01, 1.0])
		return
	var bare: float = r.get("bare_limb", 0.2)
	p.mood = rng.randf()
	match style:
		"spray":
			# Boughs that fall then rise again: a roof of two leaning sprays along the limb, and a curtain
			# of twigs hanging under it. Never a flat card: it would vanish seen from the side.
			var n := maxi(int(length * (1.0 - bare) / (size * 0.36)), 2)
			for i in n:
				var t := bare + (1.0 - bare) * (i + rng.randf_range(0.0, 0.5)) / n
				var on := _point_on(path, t)
				var along := (_point_on(path, t + 0.2) - _point_on(path, t - 0.1)).normalized()
				var side := along.cross(Vector3.UP).normalized()
				var big := size * lerpf(1.1, 0.72, t) * rng.randf_range(0.8, 1.15)
				for hand: float in [-1.0, 1.0]:
					var lay := (along + side * hand * rng.randf_range(0.15, 0.7) * (1.1 - t) + Vector3.DOWN * rng.randf_range(0.0, 0.3)).normalized()
					_card(p, on - lay * big * 0.1, lay, Vector3.UP.rotated(along, hand * rng.randf_range(0.35, 1.0)), big, r, crown, girth, false, -1.0, lerpf(0.6, 1.0, t))
				if i % 2 == 0 and t < 0.85:
					var hang := (Vector3.DOWN + along * rng.randf_range(0.3, 0.9) + side * rng.randf_range(-0.3, 0.3)).normalized()
					_card(p, on, hang, side, big * 0.6, r, crown, girth, false, -1.0, lerpf(0.45, 0.8, t))
			var end := path[path.size() - 1]
			_card(p, end - way * size * 0.4, way, Vector3.UP.rotated(way, rng.randf_range(-0.5, 0.5)), size * 0.62, r, crown, girth, true)
			# From 20 m on, the same bough in three cards as long as the limb.
			var chord := (end - from).normalized()
			var level := chord.cross(Vector3.UP).normalized()
			var whole := maxf(from.distance_to(end) * 1.14, size * 0.6)
			var wide := clampf(size * 1.6 / whole, 0.85, 1.2)
			for hand: float in [-1.0, 1.0]:
				_card(p, from, (chord + level * hand * 0.12).normalized(), Vector3.UP.rotated(chord, hand * rng.randf_range(0.7, 1.05)), whole, r, crown, girth, false, wide, 0.95, p.far)
			_card(p, from - Vector3.UP * whole * 0.1, chord, level, whole * 0.94, r, crown, girth, false, wide * 0.7, 0.65, p.far)
			# Two shorter sprays close to the trunk: it must not show like a pole.
			var turned := level * (1.0 if rng.randf() < 0.5 else -1.0)
			_card(p, from, (chord * 0.8 + turned * 0.45 + Vector3.DOWN * 0.3).normalized(), Vector3.UP.rotated(chord, rng.randf_range(-0.4, 0.4)), whole * 0.7, r, crown, girth, false, wide * 1.1, 0.75, p.far)
			_card(p, from, (chord * 0.8 - turned * 0.35 + Vector3.DOWN * 0.5).normalized(), (level + Vector3.UP * 0.6).normalized(), whole * 0.6, r, crown, girth, false, wide * 1.1, 0.6, p.far)
		"tuft", "clump", "cloud":
			# Bouquets at the ends of side twigs: sky shows between them.
			var twigs: int = r.get("twigs", 4)
			var lift: float = r.get("lift", 0.4)
			var fluff: float = r.puff
			var climb: float = r.get("up", 0.25)
			for k in twigs + 1:
				var t := 1.0 if k == twigs else lerpf(bare, 0.92, (k + rng.randf()) / twigs)
				var on := _point_on(path, t)
				var side := Vector3(rng.randfn(), rng.randfn() * 0.45 + lift, rng.randfn()).normalized()
				var span := reach * rng.randf_range(0.14, 0.3) * (0.3 if k == twigs else 1.0)
				var end := on + side * span
				p.tubes.append([PackedVector3Array([on, on + side * span * 0.55 + Vector3.DOWN * span * 0.05, end]),
						PackedFloat32Array([thick * 0.3, thick * 0.2, 0.006]), thick * 0.2, 1.0])
				var puff := fluff * rng.randf_range(0.75, 1.2)
				p.heap = [end, puff + size * 0.45]
				p.mood = rng.randf()
				if r.has("far"):
					_mass(p, r, end, float(r.far) * rng.randf_range(0.85, 1.15), side, int(r.get("sheets", 3)), crown, girth)
				for c in int(r.per_puff):
					var v := Vector3(rng.randfn(), rng.randfn() * float(r.get("flat", 0.55)), rng.randfn()).normalized()
					var lay := (v + side * 0.5 + Vector3.UP * climb).normalized()
					var big := size * rng.randf_range(0.75, 1.2)
					var center := end + v * puff * rng.randf_range(0.15, 0.7)
					var face := Vector3(rng.randfn(), rng.randfn() + 0.9, rng.randfn()).normalized()
					_card(p, center - lay * big * 0.45, lay, face, big, r, crown, girth, c == 0 and k == twigs)
		"layer":
			# Beech: flat tiers, side twigs spread in the horizontal plane.
			var n := maxi(int(length / (size * 0.3)), 3)
			for i in n:
				var t := bare + (1.0 - bare) * (i + 0.5) / n
				var on := _point_on(path, t)
				var along := (_point_on(path, t + 0.15) - _point_on(path, t - 0.1)).normalized()
				var side := along.cross(Vector3.UP).normalized() * (1.0 if i % 2 == 0 else -1.0)
				var span := reach * rng.randf_range(0.18, 0.46) * (1.15 - 0.8 * t)
				var end := on + (side + along * 0.5 + Vector3.UP * rng.randf_range(-0.2, 0.45)).normalized() * span
				p.tubes.append([PackedVector3Array([on, end]), PackedFloat32Array([thick * 0.22, 0.004]), thick * 0.1, 1.0])
				p.heap = [on.lerp(end, 0.6), size * 1.1]
				if i % 2 == 0:
					p.mood = rng.randf()
				if r.has("far") and (i * 2) % 3 < 2:
					_mass(p, r, p.heap[0], float(r.far) * rng.randf_range(0.8, 1.1), (side + along).normalized(), int(r.get("sheets", 2)), crown, girth)
				for c in int(r.per_puff):
					var lay := (side * rng.randf_range(0.2, 1.0) + along * rng.randf_range(0.2, 1.0) + Vector3.UP * rng.randf_range(-0.35, 0.5)).normalized()
					var big := size * rng.randf_range(0.75, 1.15)
					var spot := on.lerp(end, rng.randf()) + Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()) * size * 0.3
					_card(p, spot - lay * big * 0.3, lay, (Vector3.UP + Vector3(rng.randfn(), 0.0, rng.randfn()) * 0.8).normalized(), big, r, crown, girth, c == 0 and i == n - 1)
		"hang":
			# Birch: thin rising limbs, long weeping strings of small leaves.
			var n := maxi(int(length / 0.2), 4)
			for i in n:
				var t := bare + (1.0 - bare) * (i + rng.randf()) / n
				var on := _point_on(path, t)
				var out := Vector3(rng.randfn(), 0.0, rng.randfn()) * 0.28
				var mid := on + out + Vector3.UP * rng.randf_range(-0.05, 0.25)
				p.tubes.append([PackedVector3Array([on, mid, mid + out * 0.35 + Vector3.DOWN * size * 0.5]), PackedFloat32Array([0.012, 0.007, 0.003]), 0.005, 1.0])
				for c in int(r.per_puff):
					var lay := (Vector3.DOWN + out * 0.8 + Vector3(rng.randfn(), 0.0, rng.randfn()) * 0.22).normalized()
					var big := size * rng.randf_range(0.7, 1.2)
					var face := Vector3(rng.randfn(), 0.1, rng.randfn()).normalized()
					_card(p, mid + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.16 + Vector3.UP * size * (0.3 - 0.4 * c), lay, face, big, r, crown, girth, i == n - 1)


## The same bunch seen from 20 m on: two or three crossed boughs of its full size, whose planes stand
## up, so that one of them always faces the eye.
static func _mass(p: Plant, r: Dictionary, middle: Vector3, size: float, out: Vector3, count: int, crown: Vector3, girth: Vector3) -> void:
	var rng := p.rng
	var turn := rng.randf() * PI
	var lift: float = r.get("lift_far", 0.35)
	for k in count:
		var around := turn + PI * k / count + rng.randf_range(-0.25, 0.25)
		var face := Vector3(cos(around), rng.randf_range(0.1, 0.7), sin(around)).normalized()
		var way := (out * 0.8 + Vector3.UP * lift + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.35).normalized()
		var big := size * rng.randf_range(0.85, 1.1)
		_card(p, middle - way * big * 0.52, way, face, big, r, crown, girth, false, -1.0, 1.0, p.far)


static func _card(p: Plant, base: Vector3, way: Vector3, up: Vector3, size: float, r: Dictionary, crown: Vector3, girth: Vector3, keep: bool, narrow := -1.0, dim := 1.0, into: Variant = null) -> void:
	var rng := p.rng
	var center := base + way * size * 0.5
	var out := (center - crown) / girth
	var depth := clampf(out.length() * 0.95 - 0.1, 0.0, 1.0)
	if r.has("day"):
		var day: Vector3 = r.day
		depth *= lerpf(day.z, 1.0, smoothstep(day.x, day.y, center.y)) * dim
	var normal := (out.normalized() * 0.75 + Vector3.UP * 0.4).normalized()
	if r.has("sky"):
		# A crown down to the ground: its low boughs still lie open to the sky, not to the earth.
		var sky: float = r.sky
		normal = Vector3(normal.x, maxf(normal.y, 0.0) + sky, normal.z).normalized()
	depth = maxf(depth, r.get("heart", 0.0))
	var card := [base, way, up, size, narrow if narrow > 0.0 else float(r.get("narrow", 1.0)), normal, Color(depth, 1.0, rng.randf() if p.mood < 0.0 else clampf(p.mood + rng.randf_range(-0.05, 0.05), 0.0, 1.0), rng.randf()), 0.6 if r.has("day") and p.heap.is_empty() else 1.0, p.heap]
	if into is Array:
		into.append(card)
	elif keep:
		p.tips.append(card)
	else:
		p.cards.append(card)


static func _shrub(p: Plant, r: Dictionary) -> void:
	var form: String = r.get("form", "")
	if form == "ball":
		_ball(p, r)
		return
	var rng := p.rng
	var full: float = r.tall
	var reach: float = r.spread
	var girdle: float = r.trunk
	var card: float = r.card
	var per_stem: int = r.per_stem
	var climb: float = r.get("up", 0.3)
	var tall := full * rng.randf_range(0.85, 1.15)
	var spread := reach * rng.randf_range(0.85, 1.15)
	var crown := Vector3(0.0, tall * 0.45, 0.0)
	var girth := Vector3(spread, tall * 0.6, spread)
	var stems: int = r.stems
	for i in stems:
		var turn := i * 2.399 + rng.randf()
		var far := spread * sqrt((i + 0.5) / stems) * rng.randf_range(0.65, 1.0)
		var end := Vector3(cos(turn) * far, tall * (1.0 - 0.45 * pow(far / spread, 2.0)) * rng.randf_range(0.72, 1.0), sin(turn) * far)
		var foot := Vector3(cos(turn), 0.0, sin(turn)) * spread * 0.1
		var mid := foot.lerp(end, 0.5) + Vector3(cos(turn) * -0.12, 0.2, sin(turn) * -0.12) * far
		var path := PackedVector3Array([foot + Vector3.DOWN * 0.1, mid, end])
		p.tubes.append([path, PackedFloat32Array([girdle, girdle * 0.7, 0.006]), 1.0, 0.3])
		for c in per_stem:
			var t := pow((c + rng.randf()) / per_stem, 0.65)
			var on := mid.lerp(end, (t - 0.5) * 2.0) if t > 0.5 else foot.lerp(mid, t * 2.0)
			var v := Vector3(rng.randfn(), rng.randfn() * 0.6 + 0.5, rng.randfn()).normalized()
			var lay := (v + Vector3(cos(turn), 0.3, sin(turn)) * 0.4 + Vector3.UP * climb).normalized()
			var big := card * rng.randf_range(0.75, 1.2)
			var at := on + v * card * 0.35 - lay * big * 0.45
			at.y = maxf(at.y, 0.02)
			_card(p, at, lay, Vector3(rng.randfn(), rng.randfn() + 0.8, rng.randfn()).normalized(), big, r, crown, girth, c == per_stem - 1 and i % 3 == 0)


## Dense shrub that touches the ground: a few merged lobes shingled with sprigs, darker sprigs inside,
## stems hidden in the middle. `spiky`: share of sprigs pointing out; `up`: how much they rise.
static func _ball(p: Plant, r: Dictionary) -> void:
	var rng := p.rng
	var full: float = r.tall
	var reach: float = r.spread
	var girdle: float = r.trunk
	var card: float = r.card
	var climb: float = r.get("up", 0.4)
	var tall := full * rng.randf_range(0.9, 1.1)
	var spread := reach * rng.randf_range(0.9, 1.1)
	var crown := Vector3(0.0, tall * 0.4, 0.0)
	var girth := Vector3(spread, tall * 0.6, spread)
	var lobes: Array = [[Vector3(0.0, tall * 0.42, 0.0), Vector3(spread * 0.7, tall * 0.56, spread * 0.7)]]
	var around: int = r.get("lobes", 5)
	var start := rng.randf() * TAU
	for i in around:
		var turn := start + TAU * i / around + rng.randf_range(-0.35, 0.35)
		var size := rng.randf_range(0.38, 0.62)
		var middle := Vector3(cos(turn), 0.0, sin(turn)) * spread * (1.0 - size) * rng.randf_range(0.85, 1.1)
		middle.y = tall * size * rng.randf_range(0.5, 0.8)
		lobes.append([middle, Vector3(spread * size, tall * size * rng.randf_range(0.75, 0.95), spread * size)])
	for lobe: Array in lobes:
		var heart: Vector3 = lobe[0]
		var foot := Vector3(heart.x * 0.2, -0.1, heart.z * 0.2)
		var end := heart * Vector3(0.7, 0.9, 0.7)
		p.tubes.append([PackedVector3Array([foot, foot.lerp(end, 0.5) + Vector3.UP * tall * 0.05, end]),
				PackedFloat32Array([girdle, girdle * 0.7, 0.006]), 0.05, 0.3])
	var total: int = r.get("cards", 350)
	var area := 0.0
	for lobe: Array in lobes:
		var half: Vector3 = lobe[1]
		area += half.x * (half.x + half.y)
	for index in lobes.size():
		var middle: Vector3 = lobes[index][0]
		var size: Vector3 = lobes[index][1]
		var count := int(total * 2.0 * size.x * (size.x + size.y) / area)
		var low := minf(middle.y / size.y, 1.0)
		for k in count:
			var y := 1.0 - (1.0 + low) * (k + 0.5) / count
			var turn := k * 2.399 + rng.randf_range(-0.25, 0.25)
			# Under its widest ring the lobe falls straight to the ground, like a skirt.
			var ring := sqrt(maxf(1.0 - y * y, 0.0)) if y > 0.0 else 1.0 - 0.12 * y * y
			var way_out := Vector3(cos(turn) * ring, y, sin(turn) * ring)
			var deep := k % 4 == 0
			var at := middle + way_out * size * (rng.randf_range(0.45, 0.72) if deep else rng.randf_range(0.84, 1.03))
			var hidden := false
			for other in lobes.size():
				var heart: Vector3 = lobes[other][0]
				var half: Vector3 = lobes[other][1]
				if other != index and ((at - heart) / half).length() < 0.8:
					hidden = true
			if hidden and not deep:
				continue
			at.y = maxf(at.y, rng.randf_range(0.03, 0.16) * minf(tall, 1.4))
			var out := (way_out / size).normalized()
			var shake := Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.33
			var way := Vector3.ZERO
			var face := Vector3.ZERO
			if rng.randf() < float(r.get("spiky", 0.4)):
				way = (out * 0.9 + Vector3.UP * climb + shake).normalized()
				face = (out.cross(Vector3.UP) + Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
			else:
				way = (Vector3.UP - out * out.y + out * 0.45 + shake).normalized()
				face = (out + shake.cross(Vector3.ONE) * 0.8).normalized()
			var big := card * rng.randf_range(0.75, 1.2)
			if at.y < big * 0.6:
				# At the foot the sprigs lie along the ground: their bare stems would leave a gap.
				way = (out.cross(Vector3.UP) * (1.0 if rng.randf() < 0.5 else -1.0) + out * 0.5 + shake * 0.6).normalized()
				face = (out + Vector3.UP * 0.4).normalized()
			var base := at - way * big * 0.55
			base.y = maxf(base.y, 0.0)
			_card(p, base, way, face, big, r, crown, girth, false)
	# Any even share of the list covers the whole ball: rank 1 takes one sprig out of a few.
	for i in range(p.cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Array = p.cards[i]
		p.cards[i] = p.cards[j]
		p.cards[j] = held
	p.cards = p.cards.slice(0, total)


static func _build(p: Plant, r: Dictionary, port: String, rank: int, budget: int, kept: Array) -> ArrayMesh:
	var shrub: bool = r.get("shrub", false)
	var wood := Wood.new()
	var tall: float = r.tall
	var upper: Vector2 = r.get("upper", Vector2(-1, -1))
	var foot: float = r.get("dark_foot", 0.0)
	var dead := port == "dead"
	var day: Vector3 = r.get("day", Vector3.ZERO)
	var paint := func(at: Vector3) -> Color:
		var blend := 0.0
		if upper.x >= 0.0:
			blend = smoothstep(upper.x * tall, upper.y * tall, at.y)
		if foot > 0.0:
			blend = 1.0 - smoothstep(foot * 0.35, foot, at.y)
		var shade := lerpf(0.76, 1.0, smoothstep(0.0, 0.6, at.y))
		if not dead and r.has("day"):
			# Wood inside the crown stays in the shade of the leaves.
			shade *= lerpf(1.0, r.get("wood_shade", 0.36), smoothstep(day.x * 0.55, day.x * 1.1 + 0.5, at.y))
		return Color(shade, blend, 0.0, 1.0 if dead else 0.0)
	var twig_paint := func(at: Vector3) -> Color:
		var c: Color = paint.call(at)
		# Birch twigs are dark brown, not white.
		if foot > 0.0:
			c.g = 1.0
		return c
	# Limbs live among their own leaves: seen from outside the wood they are dark, never white bars.
	var limb_paint := func(at: Vector3) -> Color:
		var c: Color = paint.call(at)
		if not dead and not shrub:
			c.r *= 0.75
		return c
	# Thickest first: the wood that does not fit the budget is the thinnest.
	var order := p.tubes.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool:
		var first: float = a[2]
		var second: float = b[2]
		return first > second)
	var form: Dictionary = {} if shrub else ROOT_FORMS.get(r.get("bark", [""])[0], {})
	var girdle: float = r.trunk
	var spent := 0
	var allow := int(budget * (0.36 if rank == 0 else 0.26))
	if dead:
		allow = budget - 100
	elif shrub:
		allow = int(budget * 0.2)
	for tube: Array in order:
		var path: PackedVector3Array = tube[0]
		var radii: PackedFloat32Array = tube[1]
		var weight: float = tube[2]
		var fine: float = tube[3]
		var trunk := weight >= 1.0 and not shrub
		var sides := 3
		if rank == 0:
			sides = (32 if weight > 8.0 else 10) if trunk else (6 if weight > 0.06 else (4 if weight > 0.025 else 3))
		elif trunk:
			sides = 8 if weight > 8.0 else 4
		if rank == 1:
			# Keep every other ring, and both ends.
			var thin := PackedVector3Array()
			var thin_radii := PackedFloat32Array()
			var step := 4 if trunk else maxi((path.size() - 1) / 2, 1)
			for i in path.size() - 1:
				# The foot keeps its flare: rings at the ground, at 14 and at 66 cm.
				if i % step != 0 and not (trunk and weight > 8.0 and i < 3):
					continue
				thin.append(path[i])
				thin_radii.append(radii[i])
			thin.append(path[path.size() - 1])
			thin_radii.append(radii[radii.size() - 1])
			path = thin
			radii = thin_radii
		var rooted: bool = trunk and weight > 8.0 and not p.roots.is_empty()
		# A finer foot is paid on top of the budget: the crown keeps every twig and leaf it had.
		var cost := (path.size() - (2 if rank == 1 and trunk and weight > 8.0 else 1)) * mini(sides, 24) * 2
		if spent + cost > allow:
			continue
		spent += cost
		if rooted and not form.is_empty() and girdle > 0.2:
			sides = form.near if rank == 0 else form.far
		if rank == 0 and rooted:
			var finer := _finer_foot(path, radii)
			path = finer[0]
			radii = finer[1]
		var limb := fine > 0.6
		wood.tube(path, radii, sides, twig_paint if limb else (limb_paint if fine > 0.3 else paint), fine, r.get("flute", 0.07) if trunk and rank == 0 else 0.0,
				p.roots if trunk and weight > 8.0 else PackedVector3Array(), r.get("stout", 0.4), form if rooted else {})
	var mesh := ArrayMesh.new()
	wood.commit(mesh, kept)
	var leaves := Shapes.Builder.new()
	var total := p.cards.size() + p.tips.size()
	if total > 0:
		var per := 4 if rank == 0 else 2
		var room := (budget - spent) / per
		var full := mini(total, int(WHOLE[1 if shrub else 0]))
		var keep := mini(total, room)
		# Fewer cards, bigger: the covered area stays about the same.
		var grow_by := pow(float(maxi(full, keep)) / keep, 0.5) * (1.0 if rank == 0 else 0.95)
		if rank == 0:
			grow_by = pow(float(total) / keep, 0.45)
		# The highest card holds the height: it is drawn at both ranks, never enlarged.
		var rest := p.cards + p.tips
		var cells: bool = r.get("cells", false)
		var top: Array = rest[0]
		# Enlarged cards never rise above it.
		var ceiling := _peak(top)
		for card: Array in rest:
			var peak := _peak(card)
			if peak > ceiling:
				top = card
				ceiling = peak
		_leaf(leaves, top, grow_by, rank, 0.0, ceiling, cells)
		keep -= 1
		var tips := p.tips
		if rank == 1 and not p.far.is_empty():
			# Boughs made for this rank: at their own size, none left out but by the budget.
			rest = p.far
			tips = []
			keep = mini(room - 1, rest.size())
			grow_by = sqrt(maxf(float(rest.size()) / keep, 1.0))
		var tip_count := mini(tips.size(), maxi(keep / 6, 8))
		for i in tip_count:
			_leaf(leaves, tips[i * tips.size() / tip_count], grow_by, rank, 0.55, ceiling, cells)
		var count := mini(keep - tip_count, rest.size())
		for i in count:
			_leaf(leaves, rest[int((i + 0.5) * rest.size() / count)], grow_by, rank, 1.0, ceiling, cells)
	if leaves.vertices.is_empty():
		for k in 3:
			leaves.point(Vector3.UP * tall * 0.5, Vector3.UP, Vector2.ZERO)
		leaves.triangle(0, 1, 2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = leaves.vertices
	arrays[Mesh.ARRAY_NORMAL] = leaves.normals
	arrays[Mesh.ARRAY_TEX_UV] = leaves.uvs
	arrays[Mesh.ARRAY_COLOR] = leaves.colors
	arrays[Mesh.ARRAY_INDEX] = leaves.indices
	kept.append(arrays)
	return leaves.commit(mesh)


## How high the tip of a card stands.
static func _peak(card: Array) -> float:
	var base: Vector3 = card[0]
	var way: Vector3 = card[1]
	var size: float = card[3]
	return base.y + maxf(way.y, 0.0) * size


## A sprig card: folded along its stem near (two planes), a single quad far away. `cells`: its texture
## holds two sprigs above (rank 0) and two whole boughs below (rank 1), drawn by lot and mirrored.
static func _leaf(b: Shapes.Builder, card: Array, grow_by: float, rank: int, tip: float, ceiling: float, cells: bool) -> void:
	var way: Vector3 = card[1]
	var own: float = card[3]
	var narrow: float = card[4]
	var size := own * (1.0 + (grow_by - 1.0) * tip)
	# A bigger card grows around its middle: the silhouette does not swell.
	var stem: Vector3 = card[0]
	var base := stem + way * (own - size) * 0.5
	base.y -= maxf(base.y + maxf(way.y, 0.0) * size - ceiling, 0.0)
	var side := way.cross(card[2]).normalized()
	if side.length_squared() < 0.5:
		side = way.cross(Vector3.RIGHT).normalized()
	var face := side.cross(way).normalized()
	var normal: Vector3 = card[5]
	var tone: Color = card[6]
	var root: float = card[7] # the heart of a bouquet is darker than its tips
	var heap: Array = card[8]
	var middle := Vector3.ZERO
	var around := 1.0
	if not heap.is_empty():
		middle = heap[0]
		around = heap[1]
	var lot := int(tone.a * 4096.0)
	var light := (normal + Vector3.UP).normalized()
	var columns := 2 if rank == 0 else 1
	var first := b.vertices.size()
	for j in 2:
		for i in columns + 1:
			var u := float(i) / columns
			var fold := absf(u - 0.5) * 2.0 if columns == 2 else 0.6
			var at := base + way * size * j + side * size * narrow * (u - 0.5) - face * size * ((0.28 if rank == 0 else 0.2) * fold * narrow + 0.1 * j)
			var shade := (normal + side * (u - 0.5) * 0.6 + way * (j - 0.4) * 0.3).normalized()
			var deep := tone.r * lerpf(root, 1.0, j)
			if not heap.is_empty():
				# A bunch is a small dome: bright above and outside, dark below and towards the limb.
				var from := ((at - middle) / around).limit_length(1.0)
				shade = (normal * 0.5 + from * 0.9 + Vector3.UP * 0.1).normalized()
				deep = tone.r * lerpf(0.45, 1.0, smoothstep(-0.8, 0.6, from.dot(light)))
			var uv := Vector2(u, 1.0 - j)
			if cells:
				uv = Vector2((1.0 - u if lot % 4 > 1 else u) + lot % 2, uv.y + rank) * 0.5
			b.point(at, shade, uv, Color(deep, 0.25 + 0.6 * j, tone.b, tone.a))
	for i in columns:
		b.triangle(first + i, first + i + 1, first + i + columns + 1)
		b.triangle(first + i + 1, first + i + columns + 2, first + i + columns + 1)
