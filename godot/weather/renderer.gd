extends Node3D
## Rendu de la météo : lit `director.state` et le dessine (ciel, lumière, pluie, neige, brouillard,
## éclairs, événements rares). Ne décide de rien. Le sol et le décor lisent les globaux `wx_*`.

signal crater_formed(at: Vector3, radius: float)
signal meteor_impact(at: Vector3)

const Globals := preload("globals.gd")
const RAIN := 18000
const SPLASHES := 1600

var director: Node
var camera: Camera3D
var environment: Environment
var sun := DirectionalLight3D.new()
var sky_material := ShaderMaterial.new()
var shake := 0.0

var rain_node: MultiMeshInstance3D
var splash_node: MultiMeshInstance3D
var snow_nodes: Array[MultiMeshInstance3D] = []
var curtains: Array[MeshInstance3D] = []
var fog_layers: Array[FogVolume] = []
var lens: ColorRect

var _fade := {"aurora": 0.0, "rainbow": 0.0, "halo": 0.0, "shower": 0.0}
var _timer := {"aurora": 0.0, "rainbow": 0.0, "halo": 0.0, "shower": 0.0}
var _strength := {"aurora": 1.0, "rainbow": 1.0, "halo": 1.0, "shower": 1.0}
var _star_age := -1.0
var _bolt := MeshInstance3D.new()
var _bolt_material := StandardMaterial3D.new()
var _flash_light := DirectionalLight3D.new()
var _meteor: Node3D
var _meteor_from := Vector3.ZERO
var _meteor_to := Vector3.ZERO
var _meteor_age := 0.0
var _ring: MeshInstance3D
var _ring_age := -1.0
var _smoke: Array[GPUParticles3D] = []
var _rng := RandomNumberGenerator.new()


func setup(weather: Node, view: Camera3D) -> void:
	director = weather
	camera = view
	Globals.ensure()
	_rng.seed = 11
	_build_sky()
	_build_precipitation()
	_build_fog()
	_build_lens()
	_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_material.disable_fog = true
	_bolt.material_override = _bolt_material
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bolt)
	_flash_light.light_color = Color(0.72, 0.8, 1.0)
	_flash_light.shadow_enabled = true
	_flash_light.visible = false
	_flash_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_flash_light)
	director.lightning_struck.connect(_on_lightning)
	director.rare_event.connect(_on_rare)


func _build_sky() -> void:
	sky_material.shader = load("res://weather/shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.ssao_enabled = true
	environment.ssr_enabled = true
	environment.ssr_max_steps = 40
	environment.glow_enabled = true
	environment.glow_intensity = 0.4
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.0
	environment.fog_aerial_perspective = 0.4
	environment.volumetric_fog_density = 0.0
	environment.volumetric_fog_length = 60.0
	environment.volumetric_fog_albedo = Color(0.9, 0.92, 0.95)
	environment.volumetric_fog_ambient_inject = 0.5
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.light_angular_distance = 0.5
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)


func _field(count: int, mesh: Mesh, shader: String, params: Dictionary) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	for index in count:
		multi.set_instance_transform(index, Transform3D.IDENTITY)
	var material := ShaderMaterial.new()
	material.shader = load("res://weather/shaders/" + shader)
	for key: String in params:
		material.set_shader_parameter(key, params[key])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visible = false
	add_child(node)
	return node


func _build_precipitation() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	rain_node = _field(RAIN, quad, "rain.gdshader", {})
	splash_node = _field(SPLASHES, quad, "splash.gdshader", {})
	# Trois couches de neige : gros flocons flous tout près, moyens, poussière lointaine.
	for layer: Array in [[320, Vector3(8, 6, 8), 0.034, 0.8, 0.7], [5200, Vector3(20, 12, 20), 0.024, 0.45, 1.0], [12000, Vector3(48, 20, 48), 0.036, 0.6, 0.8]]:
		snow_nodes.append(_field(layer[0], quad, "snow.gdshader", {"box": layer[1], "size": layer[2], "soft": layer[3], "opacity": layer[4]}))
	for radius: float in [14.0, 30.0]:
		var tube := CylinderMesh.new()
		tube.top_radius = radius
		tube.bottom_radius = radius
		tube.height = 36.0
		tube.radial_segments = 48
		tube.cap_top = false
		tube.cap_bottom = false
		var material := ShaderMaterial.new()
		material.shader = load("res://weather/shaders/curtain.gdshader")
		material.set_shader_parameter("radius", radius)
		var node := MeshInstance3D.new()
		node.mesh = tube
		node.material_override = material
		node.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		curtains.append(node)


func _build_fog() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	var clumps := NoiseTexture3D.new()
	clumps.width = 48
	clumps.height = 48
	clumps.depth = 48
	clumps.seamless = true
	clumps.noise = noise
	# Trois nappes : au ras de l'eau, à hauteur de poitrine, et un voile plus haut.
	for layer: Array in [[-0.1, 0.9, 0.42], [1.4, 0.7, 0.14], [3.6, 1.2, 0.06]]:
		var material := FogMaterial.new()
		material.density = layer[2]
		material.density_texture = clumps
		material.edge_fade = 0.5
		material.height_falloff = 0.3
		var volume := FogVolume.new()
		volume.size = Vector3(70.0, layer[1], 70.0)
		volume.position.y = layer[0]
		volume.material = material
		volume.visible = false
		add_child(volume)
		fog_layers.append(volume)


func _build_lens() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	lens = ColorRect.new()
	lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://weather/shaders/lens.gdshader")
	lens.material = material
	lens.visible = false
	layer.add_child(lens)


func _process(delta: float) -> void:
	if director == null:
		return
	director.listener = camera.global_position
	_light()
	_precipitation()
	_rare(delta)
	_fall(delta)
	shake = maxf(shake - delta * 1.6, 0.0)
	camera.h_offset = _rng.randf_range(-1, 1) * shake * 0.06
	camera.v_offset = _rng.randf_range(-1, 1) * shake * 0.06


func _light() -> void:
	var s: RefCounted = director.state
	var toward: Vector3 = director.sun_direction()
	var up := toward.y
	var day := smoothstep(-0.1, 0.2, up)
	var storm := 1.0 if director.kind in ["storm", "thunder"] else 0.0
	storm *= smoothstep(0.7, 0.95, s.cloud)
	var veil := smoothstep(0.3, 0.95, s.cloud)
	var snowy := clampf(s.snow_depth / 0.09, 0.0, 1.0)
	var light_dir := toward
	if up > -0.04:
		sun.light_color = Color(1.0, 0.56, 0.36).lerp(Color(1.0, 0.95, 0.88), smoothstep(0.0, 0.45, up)).lerp(Color(0.86, 0.9, 0.96), veil)
		sun.light_energy = 3.2 * smoothstep(-0.04, 0.2, up) * (1.0 - veil * lerpf(0.92, 0.78, minf(s.snowfall * 2.0, 1.0))) * (1.0 - s.fog * 0.5)
		sun.light_angular_distance = lerpf(0.5, 6.0, veil)
	else:
		# Lune : lumière faible et froide, haute à l'opposé.
		light_dir = Vector3(-toward.x, 0.55, -toward.z).normalized()
		sun.light_color = Color(0.58, 0.68, 0.95)
		sun.light_energy = 0.16 * (1.0 - veil * 0.8)
	light_dir.y = maxf(light_dir.y, 0.06)
	sun.look_at_from_position(Vector3.ZERO, -light_dir.normalized(), Vector3.UP if absf(light_dir.y) < 0.99 else Vector3.RIGHT)
	sky_material.set_shader_parameter("sun_dir", toward)
	sky_material.set_shader_parameter("darkness", storm)
	environment.ambient_light_energy = (1.0 + veil * 0.35 + snowy * 0.1) * lerpf(2.6, 1.0, day) * (1.0 - snowy * 0.55 * (1.0 - day))
	environment.tonemap_exposure = lerpf(1.7, 1.0, day) * (1.0 - snowy * 0.12) * (1.0 + storm * 0.3)
	var fog_color := Color(0.02, 0.028, 0.045).lerp(Color(0.56, 0.62, 0.70), day) * lerpf(1.0, 0.45, storm)
	environment.fog_light_color = fog_color
	var fall := maxf(s.rain, s.snowfall)
	environment.fog_density = 0.0015 + s.rain * 0.010 + s.snowfall * 0.007 + s.fog * 0.012
	environment.volumetric_fog_enabled = s.fog > 0.05
	environment.volumetric_fog_density = 0.008 * s.fog
	for index in fog_layers.size():
		var volume := fog_layers[index]
		volume.visible = s.fog > 0.05
		var material := volume.material as FogMaterial
		material.density = [0.55, 0.16, 0.07][index] * s.fog
		volume.position.x = sin(Time.get_ticks_msec() * 0.00004 + index * 2.0) * 4.0
	var lens_material := lens.material as ShaderMaterial
	var open := camera.global_position.y > -100.0
	lens.visible = s.rain > 0.15 and open
	lens_material.set_shader_parameter("amount", s.rain * clampf(1.0 + camera.global_basis.z.y * -2.0, 0.3, 1.0))
	_flash_light.visible = director.flash > 0.01
	_flash_light.light_energy = director.flash * 2.2
	_bolt_material.albedo_color = Color(5.0, 5.6, 8.0, smoothstep(0.1, 0.5, director.flash))
	_bolt.visible = director.flash > 0.08
	if fall <= 0.0:
		return


func _precipitation() -> void:
	var s: RefCounted = director.state
	var day := smoothstep(-0.1, 0.2, director.sun_direction().y)
	var light := lerpf(0.10, 1.0, day) * (1.0 if not director.kind in ["storm", "thunder"] else 0.7)
	rain_node.visible = s.rain > 0.01
	rain_node.multimesh.visible_instance_count = int(RAIN * s.rain)
	splash_node.visible = s.rain > 0.01
	splash_node.multimesh.visible_instance_count = int(SPLASHES * s.rain)
	(rain_node.material_override as ShaderMaterial).set_shader_parameter("light", light)
	(splash_node.material_override as ShaderMaterial).set_shader_parameter("light", light)
	for node in snow_nodes:
		node.visible = s.snowfall > 0.01
		node.multimesh.visible_instance_count = int(node.multimesh.instance_count * s.snowfall)
		(node.material_override as ShaderMaterial).set_shader_parameter("light", light)
	for node in curtains:
		node.visible = maxf(s.rain, s.snowfall) > 0.05
		(node.material_override as ShaderMaterial).set_shader_parameter("light", light)


# --- Orage -----------------------------------------------------------------------------------------
func _on_lightning(at: Vector3, distance: float, _delay: float) -> void:
	var eye := camera.global_position
	var flat := Vector3(at.x - eye.x, 0.0, at.z - eye.z).normalized()
	var base := eye + flat * clampf(distance, 60.0, 400.0)
	base.y = 0.0
	sky_material.set_shader_parameter("flash_dir", (flat + Vector3(0, 0.25, 0)).normalized())
	_flash_light.look_at_from_position(Vector3.ZERO, -(flat + Vector3(0, 0.6, 0)).normalized())
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := flat.cross(Vector3.UP).normalized()
	var width := base.distance_to(eye) * 0.0016
	var point := base + Vector3(0, base.distance_to(eye) * 0.55, 0)
	var steps := 26
	for i in steps:
		var next := point.lerp(base, 1.0 / (steps - i))
		if i < steps - 1:
			next += side * _rng.randf_range(-1, 1) * width * 9.0
		_ribbon(tool, point, next, side * width)
		# Branches qui meurent dans l'air.
		if i % 5 == 3:
			var from := next
			var drift := side * (1.0 if _rng.randf() > 0.5 else -1.0)
			for k in 6:
				var to := from + (drift * _rng.randf_range(2, 8) - Vector3(0, _rng.randf_range(3, 8), 0)) * width
				_ribbon(tool, from, to, side * width * 0.35 * (1.0 - k / 6.0))
				from = to
		point = next
	_bolt.mesh = tool.commit()


func _ribbon(tool: SurfaceTool, a: Vector3, b: Vector3, half: Vector3) -> void:
	for point: Vector3 in [a - half, a + half, b + half, a - half, b + half, b - half]:
		tool.add_vertex(point)


# --- Événements rares ------------------------------------------------------------------------------
func _on_rare(id: StringName, data: Dictionary) -> void:
	match id:
		&"aurora":
			_timer.aurora = data.get("seconds", 120.0)
			_strength.aurora = data.get("strength", 1.0)
		&"rainbow", &"halo":
			_timer[String(id)] = data.get("seconds", 90.0)
		&"meteor_shower":
			_timer.shower = data.get("seconds", 45.0)
			_star()
		&"shooting_star":
			_star()
		&"meteorite":
			_launch(data.at)


func _star() -> void:
	# Dans le champ de la caméra, au-dessus de l'horizon.
	var fwd := -camera.global_basis.z
	var heading := atan2(fwd.z, fwd.x) + _rng.randf_range(-0.4, 0.4)
	var from := Vector3(cos(heading), _rng.randf_range(0.28, 0.45), sin(heading)).normalized()
	var to := (from + Vector3(-sin(heading), -0.35, cos(heading)) * 0.35).normalized()
	sky_material.set_shader_parameter("star_from", from)
	sky_material.set_shader_parameter("star_to", to)
	_star_age = 0.0


func _rare(delta: float) -> void:
	var dark: bool = director.sun_direction().y < -0.1
	for key: String in _timer:
		_timer[key] = maxf(_timer[key] - delta, 0.0)
		var wanted: bool = _timer[key] > 0.0
		if key in ["aurora", "shower"]:
			wanted = wanted and dark
		if key == "rainbow":
			wanted = wanted and director.state.rain < 0.3 and director.sun_direction().y > 0.0
		_fade[key] = move_toward(_fade[key], _strength[key] if wanted else 0.0, delta * 0.6)
		sky_material.set_shader_parameter(key, _fade[key])
	if _star_age >= 0.0:
		_star_age += delta / 1.1
		if _star_age > 1.0:
			_star_age = -1.0
	sky_material.set_shader_parameter("star_age", _star_age)


## Coupe net les événements en cours (changement de scène, captures).
func clear_events() -> void:
	for key: String in _timer:
		_timer[key] = 0.0
		_fade[key] = 0.0
	_star_age = -1.0


func _launch(at: Vector3) -> void:
	if _meteor != null:
		return
	var fwd := -camera.global_basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	_meteor_to = at
	_meteor_from = at + fwd.cross(Vector3.UP) * -45.0 + Vector3(0, 48, 0) + fwd * 25.0
	_meteor_age = 0.0
	_meteor = Node3D.new()
	add_child(_meteor)
	var head := MeshInstance3D.new()
	head.name = "head"
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	head.mesh = ball
	head.material_override = _glow(Color(9.0, 6.5, 3.5))
	_meteor.add_child(head)
	var trail := MeshInstance3D.new()
	trail.name = "trail"
	var material := _glow(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail.material_override = material
	_meteor.add_child(trail)
	var lamp := OmniLight3D.new()
	lamp.name = "lamp"
	lamp.light_color = Color(1.0, 0.82, 0.62)
	lamp.omni_range = 60.0
	lamp.omni_attenuation = 0.7
	lamp.light_energy = 14.0
	lamp.shadow_enabled = true
	_meteor.add_child(lamp)


func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	return material


func _fall(delta: float) -> void:
	if _ring_age >= 0.0:
		_ring_age += delta
		var radius := 0.5 + _ring_age * 22.0
		_ring.scale = Vector3(radius, 1.0, radius)
		(_ring.material_override as StandardMaterial3D).albedo_color.a = maxf(0.18 - _ring_age * 0.16, 0.0)
		if radius >= camera.global_position.distance_to(_meteor_to) and shake <= 0.0 and _ring_age < 1.0:
			shake = 1.0
		if _ring_age > 1.3:
			_ring.queue_free()
			_ring_age = -1.0
	if _meteor == null:
		return
	_meteor_age += delta / 2.6
	var head := _meteor.get_node("head") as Node3D
	var at := _meteor_from.lerp(_meteor_to, minf(_meteor_age, 1.0))
	head.position = at
	(_meteor.get_node("lamp") as Node3D).position = at + Vector3(0, 1.0, 0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := (_meteor_to - _meteor_from).normalized()
	var side := along.cross(camera.global_position - at).normalized()
	var length := minf(_meteor_age, 0.45) * _meteor_from.distance_to(_meteor_to)
	for i in 24:
		var a := i / 24.0
		var b := (i + 1) / 24.0
		var pa := at - along * length * a
		var pb := at - along * length * b
		var wa := side * (0.22 * (1.0 - a) + 0.02) * (1.0 + 0.3 * _rng.randf())
		var wb := side * (0.22 * (1.0 - b) + 0.02) * (1.0 + 0.3 * _rng.randf())
		var ca := Color(3.0, 2.0, 1.2) * (1.0 - a) * (1.0 - a)
		var cb := Color(3.0, 2.0, 1.2) * (1.0 - b) * (1.0 - b)
		ca.a = 1.0 - a
		cb.a = 1.0 - b
		for vertex: Array in [[pa - wa, ca], [pa + wa, ca], [pb + wb, cb], [pa - wa, ca], [pb + wb, cb], [pb - wb, cb]]:
			tool.set_color(vertex[1])
			tool.add_vertex(vertex[0])
	(_meteor.get_node("trail") as MeshInstance3D).mesh = tool.commit()
	if _meteor_age >= 1.0:
		_meteor.queue_free()
		_meteor = null
		_impact()


func _impact() -> void:
	director.flash = 1.6
	sky_material.set_shader_parameter("flash_dir", (_meteor_to - camera.global_position).normalized())
	_flash_light.look_at_from_position(Vector3.ZERO, -((_meteor_to - camera.global_position).normalized() + Vector3(0, 0.8, 0)).normalized())
	_bolt.mesh = null
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.985
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 6
	_ring.mesh = torus
	var material := _glow(Color(0.6, 0.55, 0.48, 0.18))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = material
	_ring.position = _meteor_to + Vector3(0, 0.2, 0)
	add_child(_ring)
	_ring_age = 0.0
	# Gerbe de terre, puis fumée qui dure : le cratère reste un lieu à découvrir.
	_puff(160, 1.6, true, Color(0.09, 0.075, 0.06, 0.85), 6.0, 13.0, -9.8, 0.35, 0.3)
	_puff(90, 6.0, false, Color(0.20, 0.19, 0.18, 0.3), 0.4, 1.0, 0.3, 0.7, 0.7)
	_puff(70, 1.4, true, Color(4.0, 1.4, 0.3, 1.0), 4.0, 11.0, -9.8, 0.05, 0.2)
	crater_formed.emit(_meteor_to, 2.2)
	meteor_impact.emit(_meteor_to)


func _puff(count: int, life: float, once: bool, color: Color, slow: float, fast: float, gravity: float, size: float, spread: float) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = gradient
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = spread
	process.direction = Vector3.UP
	process.spread = 60.0 if once else 14.0
	process.initial_velocity_min = slow
	process.initial_velocity_max = fast
	process.gravity = Vector3(0.0, gravity, 0.0)
	process.scale_min = 0.6
	process.scale_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	var curve := CurveTexture.new()
	curve.curve = grow
	process.scale_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(color, 0.0))
	fade.add_point(0.15, color)
	fade.set_color(fade.get_point_count() - 1, Color(color, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	ramp.use_hdr = true
	process.color_ramp = ramp
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if color.r > 1.0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = dot
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size * 2.0
	quad.material = material
	var particles := GPUParticles3D.new()
	particles.amount = count
	particles.lifetime = life
	particles.one_shot = once
	particles.explosiveness = 0.95 if once else 0.0
	particles.process_material = process
	particles.draw_pass_1 = quad
	particles.position = _meteor_to + Vector3(0, -0.2, 0)
	particles.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 30, 40))
	add_child(particles)
	_smoke.append(particles)


func clear_crater() -> void:
	for particles in _smoke:
		particles.queue_free()
	_smoke.clear()
	crater_formed.emit(Vector3.ZERO, 0.0)
