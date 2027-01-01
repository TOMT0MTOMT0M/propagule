extends RefCounted
## The mesh a tree casts its shadow with, made from its simple mesh (rank 1): same leaves, same shadow,
## fewer texels of the shadow map to work out (docs/monde/arbres/ombre-des-arbres.md).
##
## - The cards come from the top of the crown down: the map keeps the nearest leaf whatever the order, but a
##   card already hidden is then thrown away at less cost.
## - Each card is cut close to its leaf (`leaf_outlines.gd`), inside the card and in its plane. Read from so
##   far that the outline no longer holds what the texture keeps, the vertex shader gives the card back its
##   four corners (`UV2`: their texture coordinates).

const Outlines := preload("leaf_outlines.gd")


## `wood`, `leaves`: arrays of the two surfaces. `layer`: that of the leaf; `cells`: its texture holds four pictures. Safe to call from a thread: there, no
## sum or test on a value without a type, which may stop the game the first time two threads meet on it (Godot 4.8).
static func build(wood: Array, leaves: Array, layer: int, cells: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wood)
	var corners: PackedVector3Array = leaves[Mesh.ARRAY_VERTEX]
	var turns: PackedInt32Array = leaves[Mesh.ARRAY_INDEX]
	var count := corners.size() / 4
	# A dead tree has one point for a leaf.
	if count == 0 or corners.size() % 4 != 0 or turns.size() != count * 6:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves)
		return mesh
	var order := _from_the_top(corners, count)
	var forms: Array = Outlines.FORMS.get(layer, [])
	if forms.is_empty():
		_reorder(leaves, order)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves)
	else:
		_cut(mesh, leaves, order, forms, cells)
		# The cards may take their corners back, and the engine fits the depth of the map to these boxes.
		var box := AABB(corners[0], Vector3.ZERO)
		for v in corners:
			box = box.expand(v)
		mesh.custom_aabb = box.merge(mesh.get_aabb())
	return mesh


## These arrays as `surface_get_arrays` gives them once in a mesh, without asking the card, which would stall for each
## buffer: the engine keeps directions on 2 x 16 bits and colours on 4 x 8, and makes a tangent where there is none
## (rendering_server.cpp, 4.8). `tools/check_shades.gd` compares them with the engine's own.
static func as_read(arrays: Array) -> Array:
	var out := arrays.duplicate()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	var given: Variant = arrays[Mesh.ARRAY_TANGENT]
	var tangents := PackedFloat32Array()
	tangents.resize(normals.size() * 4)
	for i in normals.size():
		var n := normals[i]
		var along := Vector3.ZERO
		var turn := 1.0
		if given is PackedFloat32Array:
			along = Vector3(given[i * 4], given[i * 4 + 1], given[i * 4 + 2])
			turn = given[i * 4 + 3]
		else:
			along = Vector3(n.z, -n.x, n.y).cross(n.normalized()).normalized()
		normals[i] = Vector3.octahedron_decode(_packed(n.octahedron_encode()))
		# The sign goes in the half of the second number (Vector3::octahedron_tangent_encode).
		var flat := along.octahedron_encode()
		flat.y = maxf(flat.y, 1.0 / 32767.0)
		flat = flat * Vector2(1.0, 0.5) + Vector2(0.0, 0.5)
		if turn < 0.0:
			flat.y = 1.0 - flat.y
		var read := _packed(flat)
		if read == Vector2(0.0, 1.0):
			read.x = 1.0
		read = read * Vector2(1.0, 2.0) - Vector2(0.0, 1.0)
		along = Vector3.octahedron_decode(Vector2(read.x, absf(read.y)))
		tangents[i * 4] = along.x
		tangents[i * 4 + 1] = along.y
		tangents[i * 4 + 2] = along.z
		tangents[i * 4 + 3] = 1.0 if read.y >= 0.0 else -1.0
		var c := colors[i]
		colors[i] = Color(int(clampf(c.r * 255.0, 0.0, 255.0)) / 255.0, int(clampf(c.g * 255.0, 0.0, 255.0)) / 255.0,
				int(clampf(c.b * 255.0, 0.0, 255.0)) / 255.0, int(clampf(c.a * 255.0, 0.0, 255.0)) / 255.0)
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TANGENT] = tangents
	out[Mesh.ARRAY_COLOR] = colors
	return out


static func _packed(at: Vector2) -> Vector2:
	var wide := (at * 65535.0).clamp(Vector2.ZERO, Vector2.ONE * 65535.0)
	return Vector2(int(wide.x) / 65535.0, int(wide.y) / 65535.0)


## True if the leaves of this mesh ask for the matter that gives the cards their corners back.
static func is_cut(mesh: ArrayMesh) -> bool:
	return mesh.surface_get_format(1) & Mesh.ARRAY_FORMAT_CUSTOM0 != 0


## The outlines were made from these very pictures, for at least this `mip_gain`: else an error, for they may cut into
## the leaf. `path`: with %s for the name of the leaf.
static func check(layer: int, path: String, skin: ShaderMaterial, cells: bool) -> bool:
	if not Outlines.FORMS.has(layer):
		return true
	var made: Array = Outlines.MADE_FROM[layer]
	var gain: Variant = skin.get_shader_parameter("mip_gain")
	if gain == null:
		var line := RegEx.create_from_string("uniform float mip_gain = ([0-9.]+)").search(skin.shader.code)
		gain = float(line.get_string(1)) if line != null else INF
	if FileAccess.get_md5(path % made[0]) != made[1] or gain > made[2] + 1e-4 or (Outlines.FORMS[layer].size() == 2) != cells:
		push_error("TREE SHADES: leaf_%s_c.webp, its mip_gain or its cells have changed: run tools/leaf_outlines.py" % made[0])
		return false
	return true


## Cards, the highest first: seen from the sun, the others are behind.
static func _from_the_top(vertices: PackedVector3Array, count: int) -> Array:
	var high := PackedFloat32Array()
	for n in count:
		high.append(vertices[n * 4].y + vertices[n * 4 + 3].y)
	var order := range(count)
	order.sort_custom(func(a: int, b: int) -> bool: return high[a] > high[b])
	return order


static func _reorder(leaves: Array, order: Array) -> void:
	var from: PackedInt32Array = leaves[Mesh.ARRAY_INDEX]
	var to := PackedInt32Array()
	for n: int in order:
		to.append_array(from.slice(n * 6, n * 6 + 6))
	leaves[Mesh.ARRAY_INDEX] = to


## Corners of a card (tree_forms.gd, `_leaf`): 0 and 1 at the stem, 2 and 3 at the tip, 0 to 1 across. It is drawn as
## two triangles, 0 1 2 and 3 2 1, which the wind folds along 1 2: the outline is cut there too, so that each part
## stays in the plane of its triangle. For each of its corners: a and how to go from there to b and c (`CUSTOM0`,
## `CUSTOM1`, with its share of each), their normals and how much they flutter (`CUSTOM2`, `CUSTOM3`).
static func _cut(mesh: ArrayMesh, leaves: Array, order: Array, forms: Array, cells: bool) -> void:
	var vertices: PackedVector3Array = leaves[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = leaves[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = leaves[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = leaves[Mesh.ARRAY_COLOR]
	var at := PackedVector3Array()
	var normal := PackedVector3Array()
	var uv := PackedVector2Array()
	var color := PackedColorArray()
	var corner_uv := PackedVector2Array()
	var to_b := PackedFloat32Array()
	var to_c := PackedFloat32Array()
	var give_b := PackedByteArray()
	var give_c := PackedByteArray()
	var indices := PackedInt32Array()
	# The same cuts for every card of a form, seen from one side or the other.
	var cuts := {}
	for n: int in order:
		var first_corner := n * 4
		var low := uvs[first_corner].min(uvs[first_corner + 1]).min(uvs[first_corner + 2])
		var kind := int(low.x > 0.25) if cells else 0
		var mirrored := uvs[first_corner].x > uvs[first_corner + 1].x
		var key := kind * 2 + int(mirrored)
		if not cuts.has(key):
			cuts[key] = _halves(_outline(forms[kind], mirrored))
		var halves: Array = cuts[key]
		var first := at.size()
		for part in 3:
			# The half of the stem, the fold, the half of the tip.
			var a := first_corner + (3 if part == 2 else 0)
			var b := first_corner + (2 if part == 2 else 1)
			var c := first_corner + (1 if part == 2 else 2)
			var points: Array = halves[part]
			for rank in points.size():
				var p: Vector2 = points[rank]
				var share := Vector2.ONE - p if part == 2 else p
				at.append(vertices[a] + (vertices[b] - vertices[a]) * share.x + (vertices[c] - vertices[a]) * share.y)
				normal.append(normals[a])
				uv.append(uvs[a] + (uvs[b] - uvs[a]) * share.x + (uvs[c] - uvs[a]) * share.y)
				# Red, which a shadow does not need: the corner it goes back to, a, b or c.
				var goal := 0 if part != 1 else rank + 1
				corner_uv.append(uvs[[a, b, c][goal]])
				color.append(Color(goal * 0.5, colors[a].g, colors[a].b, colors[a].a))
				_way(to_b, vertices[b] - vertices[a], share.x)
				_way(to_c, vertices[c] - vertices[a], share.y)
				_give(give_b, normals[b], colors[b].g)
				_give(give_c, normals[c], colors[c].g)
		var before: Array = halves[0]
		var fold := first + before.size()
		var began := indices.size()
		_fill(indices, [fold] + range(first, fold) + [fold + 1])
		_fill(indices, [fold + 1] + range(fold + 2, at.size()) + [fold])
		# Each triangle starts with a corner off the fold, which tells it the plane of its half (`flat` in the shader).
		for i in range(began, indices.size(), 3):
			while indices[i] == fold or indices[i] == fold + 1:
				var last := indices[i]
				indices[i] = indices[i + 1]
				indices[i + 1] = indices[i + 2]
				indices[i + 2] = last
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = at
	out[Mesh.ARRAY_NORMAL] = normal
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_TEX_UV2] = corner_uv
	out[Mesh.ARRAY_COLOR] = color
	out[Mesh.ARRAY_CUSTOM0] = to_b
	out[Mesh.ARRAY_CUSTOM1] = to_c
	out[Mesh.ARRAY_CUSTOM2] = give_b
	out[Mesh.ARRAY_CUSTOM3] = give_c
	out[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
			| Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)


## The outline of `leaf_outlines.gd` in the frame of the card: across, then from the stem to the tip.
static func _outline(form: Array, mirrored: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, form.size(), 4):
		var across: float = form[i]
		var down: float = form[i + 1]
		out.append(Vector2(1.0 - across if mirrored else across, 1.0 - down))
	return out


## A convex outline cut along x + y = 1: [its corners before, its two points on the line, its corners after], in turn.
## Of the two points, the one nearer to corner 1 (x = 1) comes first.
static func _halves(outline: PackedVector2Array) -> Array:
	var before := []
	var after := []
	var entry := Vector2.INF
	var leaving := Vector2.INF
	var count := outline.size()
	var start := 0
	for i in count:
		if _past(outline[i - 1]) >= 0.0 and _past(outline[i]) < 0.0:
			start = i
	for k in count:
		var p := outline[(start + k) % count]
		var last := outline[(start + k - 1 + count) % count]
		if (_past(last) < 0.0) != (_past(p) < 0.0):
			var on := last.lerp(p, _past(last) / (_past(last) - _past(p)))
			if k == 0:
				entry = on
			else:
				leaving = on
		(before if _past(p) < 0.0 else after).append(p)
	if entry.x < leaving.x:
		before.reverse()
		after.reverse()
		return [before, [leaving, entry], after]
	return [before, [entry, leaving], after]


static func _past(p: Vector2) -> float:
	return p.x + p.y - 1.0


static func _way(into: PackedFloat32Array, way: Vector3, share: float) -> void:
	into.append_array([way.x, way.y, way.z, share])


static func _give(into: PackedByteArray, normal: Vector3, much: float) -> void:
	var at := into.size()
	into.resize(at + 8)
	into.encode_half(at, normal.x)
	into.encode_half(at + 2, normal.y)
	into.encode_half(at + 4, normal.z)
	into.encode_half(at + 6, much)


## Triangles of a convex outline, from one side to the other rather than a fan: no sliver.
static func _fill(into: PackedInt32Array, outline: Array) -> void:
	var low := 1
	var high := outline.size() - 1
	var last := 0
	var turn := true
	while low < high:
		into.append_array([outline[last], outline[low], outline[high]])
		if turn:
			last = low
			low += 1
		else:
			last = high
			high -= 1
		turn = not turn
