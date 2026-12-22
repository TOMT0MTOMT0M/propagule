extends Node3D
## Studio photo : une créature générée, sa peau procédurale, une prise de vue.
## Arguments après `--` : `--creature=0..2`, `--view=wide|close|macro`.
## Au clavier : flèches gauche et droite pour changer de créature, Tab pour changer de vue.

const SkinMesh := preload("res://creature/scripts/skin_mesh.gd")
const SkinPresets := preload("res://creature/scripts/skin_presets.gd")
const LENGTH := 2.0
const SHADERS := "res://creature/shaders/"

var _index := 0
var _view := "wide"
var _stage: Node3D
var _camera := Camera3D.new()
var _backdrop: AreaLight3D


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--creature="):
			_index = clampi(
				int(argument.trim_prefix("--creature=")), 0, SkinPresets.LIST.size() - 1
			)
		elif argument.begins_with("--view="):
			_view = argument.trim_prefix("--view=")
	_quality()
	_environment()
	_lights()
	add_child(_camera)
	_lens()
	_show()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var count := SkinPresets.LIST.size()
	match (event as InputEventKey).keycode:
		KEY_RIGHT:
			_index = (_index + 1) % count
		KEY_LEFT:
			_index = (_index + count - 1) % count
		KEY_TAB:
			_view = {"wide": "close", "close": "macro", "macro": "wide"}[_view]
		_:
			return
	_show()


func _quality() -> void:
	var viewport := get_viewport()
	viewport.use_taa = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.positional_shadow_atlas_size = 8192
	RenderingServer.positional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH
	)
	RenderingServer.sub_surface_scattering_set_quality(
		RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH
	)
	RenderingServer.sub_surface_scattering_set_scale(0.035, 0.02)
	RenderingServer.camera_attributes_set_dof_blur_quality(
		RenderingServer.DOF_BLUR_QUALITY_HIGH, true
	)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)


func _environment() -> void:
	var sky := Sky.new()
	sky.sky_material = _material("studio_sky")
	sky.radiance_size = Sky.RADIANCE_SIZE_512
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.75
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.25
	environment.ssao_enabled = true
	environment.ssao_radius = 0.22
	environment.ssao_intensity = 2.2
	environment.ssao_light_affect = 0.35
	environment.ssil_enabled = true
	environment.ssil_radius = 0.6
	environment.ssil_intensity = 0.8
	environment.glow_enabled = true
	environment.glow_intensity = 0.12
	environment.glow_bloom = 0.02
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.08
	var node := WorldEnvironment.new()
	node.environment = environment
	add_child(node)


func _lights() -> void:
	# La tête regarde vers +Z, l'appareil est du côté +X +Z : lumière principale de son côté,
	# contre-jour froid à l'opposé.
	_softbox(Vector3(0.9, 3.0, 3.4), Vector2(1.5, 1.5), Color(1.0, 0.945, 0.87), 13.0)
	_softbox(Vector3(-3.2, 2.3, -2.2), Vector2(0.7, 2.0), Color(0.80, 0.90, 1.0), 5.5)
	_backdrop = _softbox(Vector3(-4.5, 4.2, -4.5), Vector2(3.0, 1.0), Color.WHITE, 9.0)
	_backdrop.shadow_enabled = false
	_backdrop.look_at(Vector3(-6.0, 0.6, -8.0))


func _softbox(from: Vector3, size: Vector2, color: Color, energy: float) -> AreaLight3D:
	var light := AreaLight3D.new()
	light.area_size = size
	light.area_range = 14.0
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = true
	light.shadow_bias = 0.02
	light.shadow_normal_bias = 0.6
	light.position = from
	add_child(light)
	light.look_at(Vector3(0.0, 0.25, 0.0))
	return light


func _lens() -> void:
	var layer := CanvasLayer.new()
	var rect := ColorRect.new()
	rect.material = _material("lens")
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	add_child(layer)


func _material(shader_name: String, values: Dictionary = {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + shader_name + ".gdshader")
	for key: String in values:
		var value: Variant = values[key]
		if value is Array:
			value = Vector4(value[0], value[1], value[2], value[3])
		material.set_shader_parameter(key, value)
	return material


func _show() -> void:
	if _stage != null:
		_stage.queue_free()
	_stage = Node3D.new()
	add_child(_stage)
	var preset := SkinPresets.LIST[_index]
	var body: SkinMesh = SkinMesh.read("res://creature/meshes/%s.skin" % preset["name"])
	if body == null:
		return
	var box := body.mesh.get_aabb()
	var scale_factor := LENGTH / box.size.z
	var root := Node3D.new()
	root.scale = Vector3.ONE * scale_factor
	var middle := box.get_center()
	# Un rien d'enfoncement : le poids marque le sol.
	root.position = -Vector3(middle.x, box.position.y, middle.z) * scale_factor
	root.position.y -= float(preset["sink"])
	_stage.add_child(root)

	var skin := _material("skin", preset["skin"])
	var eyes: Array = body.meta["eyes"]
	skin.set_shader_parameter("unit_scale", scale_factor)
	var radius := float(body.meta["eye_radius"])
	var orbits := PackedVector4Array()
	for eye: Dictionary in eyes:
		var at := _vector(eye["rest"])
		orbits.append(Vector4(at.x, at.y, at.z, radius))
	skin.set_shader_parameter("orbit_count", mini(orbits.size(), 8))
	orbits.resize(8)
	skin.set_shader_parameter("orbits", orbits)
	var instance := MeshInstance3D.new()
	instance.mesh = body.mesh
	instance.material_override = skin
	root.add_child(instance)
	for eye: Dictionary in eyes:
		var ball := _eye(eye, float(body.meta["eye_radius"]), preset["eye"])
		root.add_child(ball)
		# La même sphère, un peu plus grande, percée en amande : les paupières.
		var lids := ball.duplicate() as MeshInstance3D
		var cover := (ball.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		cover.set_shader_parameter("shell", 1.0)
		for key: String in preset["skin"]:
			cover.set_shader_parameter(key, preset["skin"][key])
		cover.set_shader_parameter("rest_place", ball.transform)
		lids.material_override = cover
		root.add_child(lids)
	if int(preset["hair"]) > 0:
		root.add_child(_hair(body, int(preset["hair"]), scale_factor))
	_stage.add_child(_cyclorama(preset["ground"]))
	_backdrop.light_color = preset["back"]
	_frame(preset["views"][_view], body, root)


func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _eye(data: Dictionary, radius: float, look: Dictionary) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	var node := MeshInstance3D.new()
	node.mesh = sphere
	node.material_override = _material("eye", look)
	var out := _vector(data["out"]).normalized()
	var up := _vector(data["up"]).normalized()
	# Le regard part un peu vers l'avant.
	out = (out + _vector(data["forward"]) * 0.18).normalized()
	var side := up.cross(out).normalized()
	node.transform = Transform3D(
		Basis(side, out.cross(side), out).scaled(Vector3.ONE * radius), _vector(data["center"])
	)
	return node


## Duvet clairsemé, plus dense sur le dos : de vrais brins, que le contre-jour accroche.
func _hair(body: SkinMesh, count: int, scale_factor: float) -> MultiMeshInstance3D:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var strands: Array[Transform3D] = []
	var tones := PackedFloat32Array()
	var triangles := body.indices.size() / 3
	var tail := Vector3(0.0, -0.35, -1.0)
	for attempt in count * 4:
		if strands.size() >= count:
			break
		var t := random.randi_range(0, triangles - 1) * 3
		var a := body.indices[t]
		var dorsal := body.baked[a * 4 + 1]
		if random.randf() > 0.05 + 0.95 * smoothstep(0.6, 1.0, dorsal):
			continue
		var weight := random.randf()
		var root_at := body.positions[a].lerp(body.positions[body.indices[t + 1]], weight)
		root_at = root_at.lerp(body.positions[body.indices[t + 2]], random.randf() * 0.5)
		var normal := body.normals[a]
		var jitter := Vector3(random.randfn(), random.randfn(), random.randfn()) * 0.28
		var up := (normal + tail * 0.35 + jitter).normalized()
		var lean := tail - up * tail.dot(up)
		if lean.length() < 0.01:
			continue
		lean = lean.normalized()
		var length := lerpf(0.02, 0.085, pow(random.randf(), 2.0)) * lerpf(0.6, 1.1, dorsal)
		var basis := Basis(up.cross(lean), up, lean) * length
		strands.append(Transform3D(basis, root_at - normal * 0.012))
		tones.append(random.randf())
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _strand()
	multimesh.instance_count = strands.size()
	for i in strands.size():
		multimesh.set_instance_transform(i, strands[i])
		multimesh.set_instance_custom_data(i, Color(tones[i], 0.0, 0.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = _material("hair", {"width": 0.0013 * scale_factor})
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _strand() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for step in 6:
		for side in 2:
			tool.set_uv(Vector2(side, step / 5.0))
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(Vector3(side - 0.5, step / 5.0, 0.0))
	return tool.commit()


## Sol et fond d'un seul tenant, comme un rouleau de studio.
func _cyclorama(tone: Color) -> MeshInstance3D:
	var profile := PackedVector2Array([Vector2(9.0, 0.0), Vector2(2.0, 0.0), Vector2(-3.0, 0.0)])
	for i in range(1, 17):
		var angle := i / 16.0 * PI * 0.5
		profile.append(Vector2(-3.0 - sin(angle) * 4.0, 4.0 - cos(angle) * 4.0))
	profile.append(Vector2(-7.0, 12.0))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a := Vector3(-16.0, profile[i].y, profile[i].x)
		var b := Vector3(16.0, profile[i].y, profile[i].x)
		var c := Vector3(-16.0, profile[i + 1].y, profile[i + 1].x)
		var d := Vector3(16.0, profile[i + 1].y, profile[i + 1].x)
		for vertex: Vector3 in [a, c, b, b, c, d]:
			tool.add_vertex(vertex)
	tool.index()
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _material("ground", {"tone": tone})
	return node


func _frame(view: Dictionary, body: SkinMesh, root: Node3D) -> void:
	var azimuth := deg_to_rad(float(view["azimuth"]))
	var height := deg_to_rad(float(view["height"]))
	var away := Vector3(sin(azimuth) * cos(height), sin(height), cos(azimuth) * cos(height))
	var eye := root.transform * _vector(body.meta["eyes"][0]["center"])
	var at: Array = view["at"]
	var target := eye
	match _view:
		"wide":
			target = root.transform * _spine(body, float(at[0]))
			target.y = float(at[1])
		"close":
			target += Vector3(away.z, 0.0, -away.x).normalized() * float(at[0]) * 2.0
			target.y += float(at[1])
		"macro":
			target = root.transform * _flank(body, float(at[0]), away)
	_camera.position = target + away * float(view["distance"])
	_camera.look_at(target)
	_camera.fov = float(view["fov"])
	# Le fond suit la caméra : il reste droit dans l'image.
	_stage.get_child(1).rotation.y = azimuth
	var subject := target if _view == "macro" else eye
	var focus := (subject - _camera.position).dot(-_camera.basis.z)
	var near := _view != "wide"
	var attributes := CameraAttributesPractical.new()
	attributes.dof_blur_far_enabled = true
	attributes.dof_blur_far_distance = focus + (0.08 if near else 0.8)
	attributes.dof_blur_far_transition = 0.6 if near else 2.5
	attributes.dof_blur_near_enabled = true
	attributes.dof_blur_near_distance = focus - (0.12 if near else 0.5)
	attributes.dof_blur_near_transition = 0.4 if near else 1.0
	attributes.dof_blur_amount = 0.10 if near else 0.08
	_camera.attributes = attributes


## Centre du corps posé à cette fraction de la longueur.
func _spine(body: SkinMesh, fraction: float) -> Vector3:
	var box := body.mesh.get_aabb()
	var z := box.position.z + box.size.z * fraction
	var sum := Vector3.ZERO
	var hits := 0
	for point in body.positions:
		if absf(point.z - z) < box.size.z * 0.02:
			sum += point
			hits += 1
	return sum / maxi(hits, 1)


## Point du flanc qui fait face à l'appareil, à cette fraction de la longueur.
func _flank(body: SkinMesh, fraction: float, away: Vector3) -> Vector3:
	var box := body.mesh.get_aabb()
	var z := box.position.z + box.size.z * fraction
	var best := -INF
	var found := Vector3.ZERO
	for i in body.positions.size():
		var point := body.positions[i]
		if absf(point.z - z) > box.size.z * 0.02 or point.y < box.size.y * 0.35:
			continue
		var score := body.normals[i].dot(away)
		if score > best:
			best = score
			found = point
	return found
