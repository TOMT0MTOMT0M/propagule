extends SceneTree
## Preview harness for small world props.
## Usage: godot --path godot --script res://props/_preview.gd -- <prop_name>
## Loads res://props/<prop_name>.gd, calls `static func build(rng_seed: int) -> Node3D`
## for three seeds, prints vertex counts and bounds, saves out/props/<prop_name>.png.

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("PROP: missing prop name")
		quit(2)
		return
	var prop_name: String = args[0]
	var script: Variant = load("res://props/%s.gd" % prop_name)
	if script == null:
		print("PROP: FAIL cannot load res://props/%s.gd" % prop_name)
		quit(1)
		return
	get_root().size = Vector2i(1920, 1080)
	var world := Node3D.new()
	get_root().add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.70, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.80, 0.90)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.33, 0.31, 0.26)
	gm.roughness = 1.0
	ground.material_override = gm
	world.add_child(ground)

	var total := AABB()
	var first := true
	var ok := true
	var holders: Array[Node3D] = []
	for i in 3:
		var node: Variant = script.build(i + 1)
		if not (node is Node3D):
			print("PROP: FAIL build(%d) did not return a Node3D" % (i + 1))
			ok = false
			continue
		holders.append(node)
		world.add_child(node)
		var info := _measure(node)
		print("PROP: seed %d vertices %d triangles %d size %s" % [i + 1, info.vertices, info.triangles, str(info.box.size.snapped(Vector3.ONE * 0.001))])
		if info.vertices == 0:
			ok = false
		if first:
			total = info.box
			first = false
		else:
			total = total.merge(info.box)
	if holders.is_empty():
		print("PROP: FAIL nothing built")
		quit(1)
		return
	var span: float = max(total.size.x, max(total.size.y, total.size.z))
	span = max(span, 0.02)
	var gap := span * 1.15
	for i in holders.size():
		holders[i].position = Vector3((i - (holders.size() - 1) * 0.5) * gap, 0.0, 0.0)
		holders[i].rotation.y = i * 1.1
	var cam := Camera3D.new()
	cam.fov = 35.0
	cam.near = span * 0.02
	cam.far = span * 200.0
	world.add_child(cam)
	var dist := (gap * (holders.size() - 1) * 0.5 + span * 0.6) / tan(deg_to_rad(29.0))
	cam.position = Vector3(0.0, span * 0.9 + dist * 0.28, dist)
	cam.look_at(Vector3(0.0, total.size.y * 0.4, 0.0))
	cam.current = true
	for f in 12:
		await process_frame
	var img := get_root().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://").path_join("../out/props")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("%s.png" % prop_name)
	img.save_png(path)
	print("PROP: image %s" % path)
	print("PROP: PASS" if ok else "PROP: FAIL empty mesh")
	quit(0 if ok else 1)

func _measure(root: Node3D) -> Dictionary:
	var out := {"vertices": 0, "triangles": 0, "box": AABB()}
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n.mesh != null:
			var mi := n as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				out.vertices += verts.size()
				var idx: Variant = arrays[Mesh.ARRAY_INDEX]
				out.triangles += (idx.size() if idx != null else verts.size()) / 3
			var box: AABB = mi.global_transform * mi.mesh.get_aabb() if mi.is_inside_tree() else mi.transform * mi.mesh.get_aabb()
			if first:
				out.box = box
				first = false
			else:
				out.box = out.box.merge(box)
	return out
