extends SceneTree
## Preview of the tree species under a neutral daylight, with a 1.8 m figure for scale.
## godot --path godot --script res://landscape/trees/_preview.gd -- <out dir> <id>[,<id>...] [seed]
## Per species: <id>_5m.png (rank 0 at 5 m: trunk and low crown), <id>_40m.png (rank 1, as seen in the
## game), <id>_40m_r0.png (rank 0, to compare), <id>_seeds.png (two seeds of two variants).

const Species := preload("species.gd")

var _world: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var ids: PackedStringArray = args[1].split(",")
	var game_seed := int(args[2]) if args.size() > 2 else 0
	DirAccess.make_dir_recursive_absolute(out)
	get_root().size = Vector2i(1920, 1080)
	get_root().msaa_3d = Viewport.MSAA_4X
	_stage()
	for id in ids:
		var count := Species.variants(id)
		var shrub: bool = Species.SPECIES[id].get("shrub", false)
		var row: Array[Node3D] = []
		for v in count:
			var tris := [0, 0]
			for rank in 2:
				var mesh := Species.mesh(id, v, rank, game_seed)
				for k in mesh.get_surface_count():
					tris[rank] += (mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			print("TREES: %s v%d %s rank0 %d rank1 %d height %.1f m" % [id, v, Species.SPECIES[id].ports[v], tris[0], tris[1], Species.mesh(id, v, 0, game_seed).get_aabb().end.y])
		# Near: the forest variant at 5 m, the edge one further on the right.
		var gap: float = Species.SPECIES[id].spread * 2.0
		var near: Array = [[0, Vector3.ZERO], [2 if count > 3 else 1, Vector3(maxf(gap * 0.8, 2.0), 0, -gap * 0.9)]]
		for entry: Array in near:
			row.append(_plant(id, entry[0], 0, game_seed, entry[1]))
		if shrub:
			row.append(_figure(Vector3(-gap * 0.6 - 0.6, 0, 0)))
			await _shot(out.path_join(id + "_5m.png"), Vector3(0, 1.6, 5.0), Vector3(0, 0.9, 0), 55.0)
		else:
			row.append(_figure(Vector3(-1.4, 0, 0.3)))
			await _shot(out.path_join(id + "_5m.png"), Vector3(0, 1.7, 5.0), Vector3(0.3, 3.6, 0), 68.0)
		_clear(row)
		var high: float = Species.SPECIES[id].tall
		var step := maxf(gap * 1.15, high * 0.36)
		var far := 14.0 if shrub else 40.0
		var fov := 30.0 if shrub else 46.0
		if shrub:
			step = gap * 1.25
		for rank in [1, 0]:
			for v in count:
				row.append(_plant(id, v, rank, game_seed, Vector3((v - (count - 1) * 0.5) * step, 0, 0)))
			row.append(_figure(Vector3(-step * count * 0.5 + 0.2, 0, 1.0)))
			var back := maxf(far, step * count / (1.6 * tan(deg_to_rad(fov * 0.5)) * 1.78))
			await _shot(out.path_join("%s_40m%s.png" % [id, "" if rank == 1 else "_r0"]), Vector3(0, 1.7, back), Vector3(0, high * 0.42, 0), fov)
			_clear(row)
		var slot := 0
		for v: int in [0, 2 if count > 2 else 1]:
			for s: int in [game_seed, game_seed + 1]:
				row.append(_plant(id, v, 0, s, Vector3((slot - 1.5) * step, 0, 0)))
				slot += 1
		var reach := maxf(far, step * 4.0 / (1.6 * tan(deg_to_rad(fov * 0.5)) * 1.78))
		await _shot(out.path_join(id + "_seeds.png"), Vector3(0, 1.7, reach), Vector3(0, high * 0.42, 0), fov)
		_clear(row)
	print("TREES: preview done")
	quit(0)


func _plant(id: String, variant: int, rank: int, game_seed: int, at: Vector3) -> Node3D:
	var node := MeshInstance3D.new()
	node.mesh = Species.mesh(id, variant, rank, game_seed)
	var skins := Species.skins(id)
	for k in 2:
		node.set_surface_override_material(k, skins[k])
	node.position = at
	_world.add_child(node)
	return node


func _figure(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	var dull := StandardMaterial3D.new()
	dull.albedo_color = Color(0.22, 0.12, 0.10)
	for part: Array in [[0.11, 0.85, Vector3(-0.11, 0.43, 0)], [0.11, 0.85, Vector3(0.11, 0.43, 0)], [0.22, 0.75, Vector3(0, 1.18, 0)], [0.12, 0.24, Vector3(0, 1.68, 0)]]:
		var node := MeshInstance3D.new()
		var shape := CapsuleMesh.new()
		shape.radius = part[0]
		shape.height = part[1]
		node.mesh = shape
		node.position = part[2]
		node.material_override = dull
		root.add_child(node)
	_world.add_child(root)
	return root


func _clear(row: Array[Node3D]) -> void:
	for node in row:
		node.queue_free()
	row.clear()


func _shot(path: String, from: Vector3, to: Vector3, fov: float) -> void:
	_cam.position = from
	_cam.look_at(to)
	_cam.fov = fov
	for _i in 30:
		await process_frame
	get_root().get_texture().get_image().save_png(path)
	print("TREES: image ", path)


func _stage() -> void:
	_world = Node3D.new()
	get_root().add_child(_world)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.30, 0.46, 0.70)
	sky_material.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sky_material.ground_bottom_color = Color(0.16, 0.15, 0.12)
	sky_material.ground_horizon_color = Color(0.55, 0.55, 0.50)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	var holder := WorldEnvironment.new()
	holder.environment = env
	_world.add_child(holder)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	_world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.14, 0.13, 0.08)
	soil.roughness = 1.0
	ground.material_override = soil
	_world.add_child(ground)
	_cam = Camera3D.new()
	_cam.far = 600.0
	_world.add_child(_cam)
	_cam.current = true
