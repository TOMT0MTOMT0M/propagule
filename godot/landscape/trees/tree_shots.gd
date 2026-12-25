extends Node
## Photographs every tree variant from VIEWS azimuths with its real materials: colour, normal, sky seen
## and light through. One tree at a time, always at the same origin (so that per-tree tints are identical
## in every view), in real metres (bark shaders measure heights). Cells are square textures; the card
## stretches them back to the tree's own width and height.
##
## Everything is averaged as linear, coverage-weighted values: pictures at SUPER times the cell size,
## strip of eight views, then every mip. Averaging encoded colours instead darkened the fringes and
## bent every normal down and away from the eye.
##   shots: albedo * coverage (sRGB, albedo / ALBEDO_MAX), coverage
##   matter: normal x, y (z faces the eye), sky seen, light through (half), all * coverage

const Skins := preload("forest_skins.gd")
const VIEWS := 8
const SUPER := 2
## Bake origin height: far above river level, so that no skin shows the foot as wet.
const LIFT := 100.0
## Part of the cell below the foot.
const FOOT := 0.025

const SHRINK := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
void fragment() {
	vec4 sum = vec4(0.0);
	vec2 cell = vec2(dFdx(UV.x), dFdy(UV.y));
	for (int j = 0; j < 8; j++) {
		for (int i = 0; i < 4; i++) {
			sum += textureLod(TEXTURE, UV + (vec2(float(i), float(j)) / vec2(4.0, 8.0) + vec2(0.125, 0.0625) - 0.5) * cell, 0.0);
		}
	}
	COLOR = sum / 32.0;
}
"""
const PACK := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D colour : filter_nearest_mipmap;
uniform sampler2D normal : filter_nearest_mipmap;
uniform sampler2D light : filter_nearest_mipmap;
uniform float level = 0.0;
uniform bool matter = false;
void fragment() {
	vec4 c = textureLod(colour, UV, level);
	if (matter) {
		COLOR = vec4(textureLod(normal, UV, level).xy, textureLod(light, UV, level).xy);
	} else {
		vec3 k = clamp(c.rgb / 0.8, 0.0, 1.0);
		COLOR = vec4(mix(k * 12.92, 1.055 * pow(k, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, k)), c.a);
	}
}
"""

## Side of a cell (px, a power of two): small plants need less.
var cell := 256
var shots: ImageTexture
var normals: ImageTexture


## `trees`: [{mesh, skins: [wood, leaves], wide, tall}], one atlas row each. `done` is called after each.
func bake(trees: Array, done := Callable()) -> void:
	# Mips below one texel per tree do not exist.
	var levels_kept := roundi(log(cell) / log(2.0)) + 1
	var shrink := ShaderMaterial.new()
	shrink.shader = Shader.new()
	shrink.shader.code = SHRINK
	var pack := Shader.new()
	pack.code = PACK
	# One byte string per level and per map: rows are whole lines, they follow each other.
	var bytes: Array = [[], []]
	for map in 2:
		for level in levels_kept:
			bytes[map].append(PackedByteArray())
	for tree: Dictionary in trees:
		var ports: Array = []
		var strips: Array[SubViewport] = []
		for pass_ in 3:
			var skins: Array = []
			for skin: ShaderMaterial in tree.skins:
				skins.append(Skins.photo(skin, pass_))
			var strip := _flat(Vector2i(VIEWS * cell, cell), true)
			for view in VIEWS:
				var port := _picture(tree, skins, view)
				ports.append(port)
				var rect := TextureRect.new()
				rect.texture = port.get_texture()
				rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				rect.position = Vector2(view * cell, 0.0)
				rect.size = Vector2(cell, cell)
				rect.material = shrink
				strip.add_child(rect)
			strips.append(strip)
		for i in 3:
			await RenderingServer.frame_post_draw
		var maps: Array[ImageTexture] = []
		for strip in strips:
			var image := strip.get_texture().get_image()
			image.convert(Image.FORMAT_RGBAH)
			image.generate_mipmaps()
			maps.append(ImageTexture.create_from_image(image))
			strip.queue_free()
		for port: SubViewport in ports:
			port.queue_free()
		var levels: Array = [[], []]
		for map in 2:
			for level in levels_kept:
				var size := Vector2i(VIEWS * cell, cell) / (1 << level)
				var out := _flat(size, false)
				var rect := ColorRect.new()
				rect.size = size
				var skin := ShaderMaterial.new()
				skin.shader = pack
				skin.set_shader_parameter("colour", maps[0])
				skin.set_shader_parameter("normal", maps[1])
				skin.set_shader_parameter("light", maps[2])
				skin.set_shader_parameter("level", float(level))
				skin.set_shader_parameter("matter", map == 1)
				rect.material = skin
				out.add_child(rect)
				levels[map].append(out)
		for i in 2:
			await RenderingServer.frame_post_draw
		for map in 2:
			for level in levels_kept:
				var image: Image = levels[map][level].get_texture().get_image()
				image.convert(Image.FORMAT_RGBA8)
				# A viewport is never less than two lines high.
				image.crop((VIEWS * cell) >> level, cell >> level)
				bytes[map][level].append_array(image.get_data())
				levels[map][level].queue_free()
		if done.is_valid():
			done.call()
	shots = _stack(bytes[0], trees.size())
	normals = _stack(bytes[1], trees.size())


func _flat(size: Vector2i, half: bool) -> SubViewport:
	var port := SubViewport.new()
	port.disable_3d = true
	port.size = size.max(Vector2i(2, 2))
	port.transparent_bg = true
	port.use_hdr_2d = half
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(port)
	return port


func _picture(tree: Dictionary, skins: Array, view: int) -> SubViewport:
	var port := SubViewport.new()
	# At least SUPER cells wide, whatever the shape of the tree.
	var high := clampi(roundi(cell * SUPER * maxf(tree.tall / tree.wide, 1.0)), cell * SUPER, 2048)
	port.size = Vector2i(maxi(roundi(high * tree.wide / tree.tall), 64), high)
	port.own_world_3d = true
	port.transparent_bg = true
	port.use_hdr_2d = true
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(port)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = tree.tall
	camera.position = Vector3(0.0, LIFT + tree.tall * (0.5 - FOOT), 200.0)
	camera.far = 400.0
	var world := Environment.new()
	world.background_mode = Environment.BG_CLEAR_COLOR
	world.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment = world
	port.add_child(camera)
	camera.make_current()
	var node := MeshInstance3D.new()
	node.mesh = tree.mesh
	for surface in skins.size():
		node.set_surface_override_material(surface, skins[surface])
	node.basis = Basis(Vector3.UP, -TAU * view / VIEWS)
	node.position = Vector3(0.0, LIFT, 0.0)
	port.add_child(node)
	return port


## Whole atlas with its mip chain. The levels past those kept are smaller than a tree: any value will do.
func _stack(levels: Array, rows: int) -> ImageTexture:
	var data := PackedByteArray()
	var wide := VIEWS * cell
	var high := rows * cell
	var level := 0
	while true:
		var need := wide * high * 4
		if level < levels.size():
			data.append_array(levels[level])
		else:
			data.append_array(levels[levels.size() - 1].slice(0, need))
		if wide == 1 and high == 1:
			break
		wide = maxi(wide / 2, 1)
		high = maxi(high / 2, 1)
		level += 1
	return ImageTexture.create_from_image(Image.create_from_data(VIEWS * cell, rows * cell, true, Image.FORMAT_RGBA8, data))
