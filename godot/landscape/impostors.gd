extends Node
## Photographie chaque arbre sous huit angles dans une seule image (couleur et normale), au chargement.

const BAKE := preload("shaders/impostor_bake.gdshader")
const VIEWS := 8
const CELL := 256

var shots: ImageTexture
var normals: ImageTexture


## `trees` : maillages (surface 0 écorce, 1 rameaux) ; `spans` : côté du carré qui contient chacun ;
## `layers` : couche de rameau de chacun.
func bake(trees: Array[ArrayMesh], spans: PackedFloat32Array, layers: PackedInt32Array, plants: Texture2DArray, detail: Texture2DArray) -> void:
	var ports: Array[SubViewport] = []
	for as_normal: bool in [false, true]:
		var port := SubViewport.new()
		port.size = Vector2i(VIEWS, trees.size()) * CELL
		port.own_world_3d = true
		port.transparent_bg = true
		port.msaa_3d = Viewport.MSAA_4X
		port.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(port)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = trees.size()
		camera.position = Vector3(VIEWS * 0.5, -trees.size() * 0.5, 50.0)
		camera.far = 100.0
		var world := Environment.new()
		world.background_mode = Environment.BG_CLEAR_COLOR
		world.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
		camera.environment = world
		port.add_child(camera)
		camera.make_current()
		for row in trees.size():
			var skins: Array[ShaderMaterial] = []
			for wood: bool in [true, false]:
				var skin := ShaderMaterial.new()
				skin.shader = BAKE
				skin.set_shader_parameter("wood", wood)
				skin.set_shader_parameter("as_normal", as_normal)
				skin.set_shader_parameter("plants", plants)
				skin.set_shader_parameter("plant_detail", detail)
				skin.set_shader_parameter("layer", float(layers[row]))
				skins.append(skin)
			for view in VIEWS:
				var node := MeshInstance3D.new()
				node.mesh = trees[row]
				node.set_surface_override_material(0, skins[0])
				node.set_surface_override_material(1, skins[1])
				# La caméra regarde vers -z : tourner l'arbre de -a revient à tourner autour de lui de a.
				node.basis = Basis(Vector3.UP, -TAU * view / VIEWS).scaled(Vector3.ONE / spans[row])
				node.position = Vector3(view + 0.5, -row - 0.975, 0.0)
				port.add_child(node)
		ports.append(port)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var out: Array[ImageTexture] = []
	for port in ports:
		var image := port.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		out.append(ImageTexture.create_from_image(image))
		port.queue_free()
	shots = out[0]
	normals = out[1]
