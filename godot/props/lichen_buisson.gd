extends RefCounted
## Lichen bush: a reindeer-type lichen cushion. A low lumpy dome covered with computed branchlets seen
## from above, fringed with small crossed cut-out sprigs: the outline is a fine lace.
## Textures: `props/tools/lichen_textures.py`. Material: `lichen.gdshader`.
## UV says the part: x < 0 a plain colour (fruit), x >= 8 the dome (tiled mat at UV - 10), else a sprig.
## Real size: about 8 to 20 cm across, standing on y = 0.

const MAX_TRIS := 1400
const TILE := 0.105  # metres covered by the mat texture
const DOME_OFFSET := Vector2(10.0, 10.0)
const DOME_RINGS := 6
const DOME_SIDES := 14
const CARDS_MOST := 150
## Vertex tints (sRGB) over the texture: grey-brown foot, untouched top.
const TINT_FOOT := Color(0.74, 0.66, 0.56)
const TINT_TOP := Color(1.0, 1.0, 1.0)

static var _maps: Array = []


static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "LichenBush"
	var soup := cushion(rng, lobes(rng, rng.randi_range(3, 5), 0.078, 0.062), MAX_TRIS)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = soup[0]
	arrays[Mesh.ARRAY_NORMAL] = soup[1]
	arrays[Mesh.ARRAY_COLOR] = soup[2]
	arrays[Mesh.ARRAY_TEX_UV] = soup[3]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# The sowing bakes in a thread and keeps no material: loading textures there would wait for the main
	# thread while it waits for us.
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		var mat := ShaderMaterial.new()
		dress(mat)
		mat.set_shader_parameter("srgb_vertex", true)
		mi.material_override = mat
	root.add_child(mi)
	return root


## Puts the lichen shader and its textures on a material.
static func dress(mat: ShaderMaterial) -> void:
	if _maps.is_empty():
		for title: String in ["mat", "mat_normal", "sprigs"]:
			var image := Image.new()
			var path := "res://props/textures/lichen_%s.webp" % title
			if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
				push_error("lichen: cannot read " + path)
				image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
			image.generate_mipmaps(title == "mat_normal")
			_maps.append(ImageTexture.create_from_image(image))
	mat.shader = load("res://props/lichen.gdshader")
	mat.set_shader_parameter("mat_map", _maps[0])
	mat.set_shader_parameter("mat_normal", _maps[1])
	mat.set_shader_parameter("sprig_map", _maps[2])


## Cushions of unequal size that touch: each is [centre, radii], a low dome standing on the ground.
static func lobes(rng: RandomNumberGenerator, count: int, spread: float, size: float) -> Array:
	var out: Array = []
	for i in count:
		var turn := i * 2.4 + rng.randf()
		var wide := size * (1.0 if i == 0 else rng.randf_range(0.45, 0.82))
		var far := 0.0 if i == 0 else spread * rng.randf_range(0.7, 1.0)
		var at := Vector3(cos(turn) * far, 0.0, sin(turn) * far)
		out.append([at, Vector3(wide, wide * rng.randf_range(0.66, 0.84), wide * rng.randf_range(0.85, 1.1))])
	return out


## Triangle soup [vertices, normals, colors (sRGB), uvs]: the domes, then the sprigs around them.
static func cushion(rng: RandomNumberGenerator, domes: Array, max_tris: int) -> Array:
	var soup: Array = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
	var top := 0.0
	var total := 0.0
	for dome: Array in domes:
		var radii: Vector3 = dome[1]
		top = maxf(top, radii.y)
		total += radii.x * radii.x
	for dome: Array in domes:
		dome.resize(3)
		dome[2] = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		_dome(soup, rng, dome, top)
	var dome_tris := domes.size() * DOME_SIDES * (DOME_RINGS * 2 - 1)
	var cards := mini(CARDS_MOST, (max_tris - dome_tris) / 4)
	for dome: Array in domes:
		var radii: Vector3 = dome[1]
		var share := int(cards * 1.3 * radii.x * radii.x / total)
		var phase := rng.randf() * TAU
		for i in share:
			# Golden spiral over the dome: even cover, no bald patch.
			var lat := acos(1.0 - (i + 0.5) / share * 0.97)
			var lon := phase + i * 2.39996 + rng.randf_range(-0.3, 0.3)
			var foot := _surface(dome, lat, lon)
			if _buried(foot, domes, dome):
				continue
			_card(soup, rng, dome, foot, _normal(dome, lat, lon), top)
	return soup


## Point of a lumpy dome, `lat` from the top.
static func _surface(dome: Array, lat: float, lon: float) -> Vector3:
	var n := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
	var phase: Vector3 = dome[2]
	var lump := 0.93 + 0.13 * sin(n.x * 5.3 + phase.x) * sin(n.z * 4.7 + phase.y) + 0.11 * sin((n.x - n.z + n.y) * 8.0 + phase.z) * sin((n.y + n.z) * 7.0 + phase.x)
	return (dome[0] as Vector3) + n * (dome[1] as Vector3) * lump


static func _normal(dome: Array, lat: float, lon: float) -> Vector3:
	lat = maxf(lat, 0.04)
	var a := _surface(dome, lat + 0.03, lon) - _surface(dome, lat - 0.03, lon)
	var b := _surface(dome, lat, lon + 0.03) - _surface(dome, lat, lon - 0.03)
	var n := b.cross(a).normalized()
	var out := (_surface(dome, lat, lon) - (dome[0] as Vector3)).normalized()
	return n if n.dot(out) > 0.0 else -n


static func _tint(at: Vector3, top: float, shade: float) -> Color:
	var c := TINT_FOOT.lerp(TINT_TOP, smoothstep(0.05, 0.75, at.y / top)) * shade
	return Color(c.r, c.g, c.b, 1.0)


static func _dome(soup: Array, rng: RandomNumberGenerator, dome: Array, top: float) -> void:
	var shift := DOME_OFFSET + Vector2(rng.randf(), rng.randf())
	var shade := rng.randf_range(0.86, 1.0)
	var radii: Vector3 = dome[1]
	var grid: Array = []
	for j in DOME_RINGS + 1:
		var lat := PI * 0.55 * j / DOME_RINGS
		var ring: Array = []
		for i in DOME_SIDES + 1:
			var lon := TAU * (i % DOME_SIDES) / DOME_SIDES
			var at := _surface(dome, lat, lon)
			# Laid from above and unrolled down the flanks: no stretching.
			var uv := shift + Vector2(cos(lon), sin(lon)) * lat * (radii.x + radii.y) * 0.5 / TILE
			ring.append([at, _normal(dome, lat, lon), _tint(at, top, shade), uv])
		grid.append(ring)
	for j in DOME_RINGS:
		for i in DOME_SIDES:
			if j > 0:
				_tri(soup, grid[j][i], grid[j][i + 1], grid[j + 1][i + 1])
				_tri(soup, grid[j][i], grid[j + 1][i + 1], grid[j + 1][i])
			else:
				_tri(soup, grid[0][i], grid[1][i + 1], grid[1][i])


static func _buried(at: Vector3, domes: Array, own: Array) -> bool:
	for dome: Array in domes:
		if dome != own and ((at - (dome[0] as Vector3)) / (dome[1] as Vector3)).length() < 0.86:
			return true
	return false


## Two crossed quads holding one sprig, leaning off the dome. Never longer than 15 % of its width.
static func _card(soup: Array, rng: RandomNumberGenerator, dome: Array, foot: Vector3, out: Vector3, top: float) -> void:
	var long := (dome[1] as Vector3).x * 2.0 * rng.randf_range(0.11, 0.145)
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	side = side.rotated(out, rng.randf() * TAU)
	var axis := out.rotated(side, rng.randf_range(0.15, 1.0))
	var cell := Vector2(rng.randi() % 2, rng.randi() % 2) * 0.5
	var shade := rng.randf_range(0.84, 1.08)
	var from := foot - out * long * 0.12
	for k in 2:
		var wide := side.rotated(axis, PI * 0.5 * k) * long * 0.74
		var quad: Array = []
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var at := from + wide * (corner.x * 2.0 - 1.0) + axis * long * (1.0 - corner.y)
			var uv := cell + Vector2(0.01 + corner.x * 0.98, 0.42 + corner.y * 0.575) * 0.5
			quad.append([at, (out * 0.8 + axis * 0.2).normalized(), _tint(at, top, shade), uv])
		_tri(soup, quad[0], quad[1], quad[2])
		_tri(soup, quad[0], quad[2], quad[3])


## Each corner is [at, normal, color, uv]. Godot takes clockwise triangles as front faces.
static func _tri(soup: Array, a: Array, b: Array, c: Array) -> void:
	var face := ((b[0] as Vector3) - (a[0] as Vector3)).cross((c[0] as Vector3) - (a[0] as Vector3))
	var order: Array = [a, c, b] if face.dot((a[1] as Vector3) + (b[1] as Vector3) + (c[1] as Vector3)) > 0.0 else [a, b, c]
	for vertex: Array in order:
		for i in 4:
			soup[i].append(vertex[i])
