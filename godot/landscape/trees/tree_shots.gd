extends Node
## Photographs every tree variant from VIEWS azimuths with its real materials: colour and normals.
## One tree at a time, always at the same origin (so that per-tree tints are identical in every view),
## in real metres (bark shaders measure heights). Cells are square textures; the card stretches them
## back to the tree's own width and height.

const Skins := preload("forest_skins.gd")
const VIEWS := 8
const CELL := 256
## Bake origin height: far above river level, so that no skin shows the foot as wet.
const LIFT := 100.0
## Part of the cell below the foot.
const FOOT := 0.025

var shots: ImageTexture
var normals: ImageTexture


## `trees`: [{mesh, skins: [wood, leaves], wide, tall}], one atlas row each.
func bake(trees: Array) -> void:
	var atlas: Array[Image] = []
	for as_normal in 2:
		atlas.append(Image.create_empty(VIEWS * CELL, trees.size() * CELL, false, Image.FORMAT_RGBA8))
	for row in trees.size():
		var tree: Dictionary = trees[row]
		var ports: Array = []
		for as_normal in 2:
			var skins: Array = []
			for skin: ShaderMaterial in tree.skins:
				skins.append(Skins.photo(skin, as_normal == 1))
			for view in VIEWS:
				var port := SubViewport.new()
				port.size = Vector2i(clampi(roundi(CELL * tree.wide / tree.tall), 64, 768), CELL)
				port.own_world_3d = true
				port.transparent_bg = true
				port.msaa_3d = Viewport.MSAA_4X
				port.render_target_update_mode = SubViewport.UPDATE_ONCE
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
				ports.append(port)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		for i in ports.size():
			var image: Image = ports[i].get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			image.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
			atlas[i / VIEWS].blit_rect(image, Rect2i(0, 0, CELL, CELL), Vector2i(i % VIEWS, row) * CELL)
			ports[i].queue_free()
	var out: Array[ImageTexture] = []
	for image in atlas:
		image.generate_mipmaps()
		out.append(ImageTexture.create_from_image(image))
	shots = out[0]
	normals = out[1]
