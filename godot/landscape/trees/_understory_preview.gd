extends SceneTree
## Every shape of the low storey, with its real matter, under a neutral daylight.
## godot --path godot --script res://landscape/trees/_understory_preview.gd -- <out dir> [seed]
## Writes leaves.png, young.png, timber.png, fine.png and prints triangles per shape.

const Understory := preload("open_understory.gd")
const Forms := preload("understory_forms.gd")
const Species := preload("species.gd")
const Skins := preload("forest_skins.gd")


## Stands for the ground: binds nothing.
class Bare:
	extends Node3D

	func bind(_skin: ShaderMaterial) -> void:
		pass


var _world := Node3D.new()
var _camera := Camera3D.new()


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	get_root().size = Vector2i(1920, 1080)
	get_root().msaa_3d = Viewport.MSAA_4X
	_stage()
	Skins.ensure()
	var bare := Bare.new()
	var low := Understory.new()
	var woods := Node3D.new()
	low.setup(woods, bare, int(args[1]) if args.size() > 1 else 1)
	_world.add_child(low)
	await low.grow_shapes()
	for title: StringName in low.forms:
		var form: Understory.Form = low.forms[title]
		var tris := form.meshes.map(func(mesh: Mesh) -> int: return mesh.get_faces().size() / 3)
		print("SHAPE: %s %s %s" % [title, tris, form.meshes[0].get_aabb().size])
	var young: Array[StringName] = []
	for id: String in Forms.SAPLINGS:
		for size in 2:
			young.append(StringName("%s_%d" % [id, size]))
	var out: String = args[0]
	await _shot(
		low, [&"fern_young", &"fern_b", &"fern_deep", &"fern_old"], 1.9, 4.4, 0, out + "/leaves.png"
	)
	await _shot(
		low,
		[&"fern_young", &"fern_b", &"fern_deep", &"fern_old"],
		1.9,
		2.6,
		1,
		out + "/leaves_far.png"
	)
	await _shot(low, young, 1.7, 6.5, 0, out + "/young.png")
	await _shot(low, young, 1.7, 6.5, 1, out + "/young_far.png")
	await _shot(
		low, [&"stump_a", &"stump_b", &"trunk_b", &"trunk_c"], 3.4, 4.5, 0, out + "/timber.png"
	)
	await _shot(low, [&"plate"], 9.0, 5.0, 0, out + "/long.png")
	await _shot(
		low, [&"branch_a", &"branch_b", &"branch_c", &"litter"], 2.0, 2.6, 0, out + "/fine.png"
	)
	quit()


func _stage() -> void:
	get_root().add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.50, 0.52)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.80, 0.90)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var holder := WorldEnvironment.new()
	holder.environment = env
	_world.add_child(holder)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	_world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	ground.mesh = plane
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.13, 0.09, 0.06)
	skin.roughness = 1.0
	ground.material_override = skin
	_world.add_child(ground)
	_camera.fov = 50.0
	_world.add_child(_camera)


func _shot(
	low: Understory, titles: Array, gap: float, back: float, rank: int, path: String
) -> void:
	var made: Array[Node] = []
	for n in titles.size():
		var form: Understory.Form = low.forms[titles[n]]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = not form.wooden
		multimesh.use_custom_data = form.wooden
		multimesh.mesh = form.meshes[mini(rank, form.meshes.size() - 1)]
		multimesh.instance_count = 1
		var at := Vector3((n - (titles.size() - 1) * 0.5) * gap, 0.0, 0.0)
		var turn := Basis(Vector3.UP, 0.5)
		if titles[n] == &"plate":
			# Its earth faces the eye.
			turn = Basis(Vector3.UP, 0.9)
			at = turn * Vector3(4.2, 0.0, 0.0)
		multimesh.set_instance_transform(0, Transform3D(turn, at))
		if form.wooden:
			var bark := float([5, 6, 0, 1][n % 4])
			multimesh.set_instance_custom_data(
				0, Color(bark, 0.85, [0.2, 0.5, 0.7, 0.4][n % 4], 0.3)
			)
		else:
			multimesh.set_instance_color(0, Color.WHITE)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		_world.add_child(node)
		made.append(node)
	_camera.look_at_from_position(Vector3(0.0, back * 0.42, back), Vector3(0.0, back * 0.1, 0.0))
	# The simple meshes only show from afar.
	Skins.look(_camera.position + (Vector3(0, 0, 25.0) if rank == 1 else Vector3.ZERO))
	for i in 12:
		await process_frame
	get_root().get_texture().get_image().save_png(path)
	for node in made:
		node.queue_free()
