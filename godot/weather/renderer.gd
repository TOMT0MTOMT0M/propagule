extends Node3D
## Rendu de la météo : lit `director.state` et le dessine (ciel, lumière, pluie, neige, brouillard,
## éclairs, événements rares). Ne décide de rien. Le sol et le décor lisent les globaux `wx_*`.

signal crater_formed(at: Vector3, radius: float)
signal meteor_impact(at: Vector3)

const Globals := preload("globals.gd")
const RAIN := 22000
const RAIN_FAR := 26000
const SPLASHES := 1000

var director: Node
var camera: Camera3D
var environment: Environment
var sun := DirectionalLight3D.new()
var sky_material := ShaderMaterial.new()
var shake := 0.0
## false : la scène a déjà son ciel et son soleil, on n'ajoute que les effets.
var manage_sky := true
## Hauteur du sol (x, z) -> y, fournie par la scène ; sinon on prend le sol sous la caméra.
var ground_height := Callable()

var rain_node: MultiMeshInstance3D
var rain_far: MultiMeshInstance3D
var drift_node: MultiMeshInstance3D
var debris_node: MultiMeshInstance3D
var splash_node: MultiMeshInstance3D
var snow_nodes: Array[MultiMeshInstance3D] = []
var curtains: Array[MeshInstance3D] = []
var fog_layers: Array[FogVolume] = []
var lens: ColorRect

var _snow_tint := Vector3.ONE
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
var _shock: MeshInstance3D
var _blast: MultiMeshInstance3D
var _plume: MultiMeshInstance3D
var _smoke_column: MultiMeshInstance3D
var _impact_age := -1.0
var _shaking := false
var _debris: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _shelter := Vector4.ZERO


func setup(weather: Node, view: Camera3D) -> void:
	director = weather
	camera = view
	Globals.ensure()
	_rng.seed = 11
	if manage_sky:
		_build_sky()
	else:
		sky_material.shader = load("res://weather/shaders/sky.gdshader")
		environment = Environment.new()
		# Le soleil reste dans l'arbre, éteint : hors de l'arbre il ne serait jamais libéré.
		sun.visible = false
		add_child(sun)
	_build_precipitation()
	_build_fog()
	_build_lens()
	_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_material.disable_fog = true
	_bolt_material.vertex_color_use_as_albedo = true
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


## Toit du gîte (centre x, z, rayon, hauteur) : ni goutte, ni éclat, ni flocon dessous.
func set_shelter(cover: Vector4) -> void:
	_shelter = cover
	for node: MultiMeshInstance3D in [rain_node, rain_far, splash_node, drift_node] + snow_nodes:
		(node.material_override as ShaderMaterial).set_shader_parameter("shelter", cover)


## Vrai quand la caméra est elle-même au sec : pas de gouttes sur l'objectif.
func _camera_sheltered() -> bool:
	var at := camera.global_position
	return at.y < _shelter.w and Vector2(at.x - _shelter.x, at.z - _shelter.y).length() < _shelter.z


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
	rain_far = _field(RAIN_FAR, quad, "rain.gdshader", {"box": Vector3(36, 18, 36)})
	drift_node = _field(420, quad, "drift.gdshader", {})
	debris_node = _field(260, quad, "debris.gdshader", {})
	splash_node = _field(SPLASHES, quad, "splash.gdshader", {})
	# Trois couches de neige : gros flocons flous tout près, moyens, poussière lointaine.
	for layer: Array in [[350, Vector3(8, 6, 8), 0.010, 0.9, 0.40], [12000, Vector3(20, 12, 20), 0.012, 0.55, 0.8], [42000, Vector3(44, 18, 44), 0.026, 0.6, 0.85]]:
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
		volume.set_meta("base", layer[0])
		volume.material = material
		volume.visible = false
		add_child(volume)
		fog_layers.append(volume)


func _build_lens() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1  # sous l'interface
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
	if director == null or camera == null:
		return
	director.listener = camera.global_position
	_light()
	_precipitation()
	_rare(delta)
	_fall(delta)
	_aftermath(delta)
	shake = maxf(shake - delta * 1.6, 0.0)
	if shake > 0.0 or _shaking:
		camera.h_offset = _rng.randf_range(-1, 1) * shake * 0.06
		camera.v_offset = _rng.randf_range(-1, 1) * shake * 0.06
		_shaking = shake > 0.0


func _light() -> void:
	var s: RefCounted = director.state
	var toward: Vector3 = director.sun_direction()
	var up := toward.y
	var day := smoothstep(-0.1, 0.2, up)
	var storm := 1.0 if director.kind in ["storm", "thunder"] else 0.0
	storm *= smoothstep(0.7, 0.95, s.cloud)
	# Sous la neige, le sol renvoie tout : la tempête reste claire.
	storm *= 1.0 - 0.8 * clampf(s.snowfall * 2.0, 0.0, 1.0)
	var veil := smoothstep(0.3, 0.95, s.cloud)
	var snowy := clampf(s.snow_depth / 0.09, 0.0, 1.0)
	var light_dir := toward
	if up > -0.04:
		sun.light_color = Color(1.0, 0.56, 0.36).lerp(Color(1.0, 0.95, 0.88), smoothstep(0.0, 0.45, up)).lerp(Color(0.86, 0.9, 0.96), veil)
		sun.light_energy = 3.2 * (1.0 - storm) * smoothstep(-0.04, 0.2, up) * (1.0 - veil * lerpf(0.92, 0.66, minf(s.snowfall * 2.0, 1.0))) * (1.0 - s.fog * 0.5)
		sun.light_angular_distance = lerpf(0.5, 6.0, veil)
		# Sous un ciel couvert la lumière vient de partout : les ombres portées s'effacent presque.
		sun.shadow_opacity = 1.0 - veil * 0.72
	else:
		# Lune : lumière faible et froide, haute à l'opposé.
		light_dir = Vector3(-toward.x, 0.55, -toward.z).normalized()
		sun.light_color = Color(0.58, 0.68, 0.95)
		sun.light_energy = 0.16 * (1.0 - veil * 0.8)
	light_dir.y = maxf(light_dir.y, 0.06)
	sun.look_at_from_position(Vector3.ZERO, -light_dir.normalized(), Vector3.UP if absf(light_dir.y) < 0.99 else Vector3.RIGHT)
	sky_material.set_shader_parameter("sun_dir", toward)
	sky_material.set_shader_parameter("darkness", storm)
	environment.ambient_light_energy = (1.0 + veil * 0.35 + snowy * 0.1) * lerpf(1.8, 1.0, day) * (1.0 - snowy * 0.45 * (1.0 - day))
	environment.tonemap_exposure = lerpf(1.4, 1.0, day) * (1.0 - snowy * 0.12) * (1.0 + s.snowfall * 0.25) * (1.0 + storm * 0.3)
	var fog_color := Color(0.02, 0.028, 0.045).lerp(Color(0.56, 0.62, 0.70), day) * lerpf(1.0, 0.45, storm)
	var gale := smoothstep(5.0, 16.0, s.wind_speed)
	# Temps de neige calme : tout est gris moyen ; on rouvre un peu l'écart entre neige et silhouettes.
	var hush := minf(s.snowfall * 2.0, 1.0) * (1.0 - gale)
	environment.adjustment_enabled = hush > 0.01
	environment.adjustment_contrast = 1.0 + 0.16 * hush
	environment.adjustment_brightness = 1.0 + 0.07 * hush
	fog_color = fog_color.lerp(Color(0.72, 0.76, 0.83) * day, s.snowfall * gale * 0.7)
	environment.fog_light_color = fog_color
	environment.fog_density = 0.0015 + s.rain * 0.010 + s.snowfall * (0.004 + gale * 0.025) + s.fog * 0.012
	environment.volumetric_fog_enabled = s.fog > 0.05
	environment.volumetric_fog_density = 0.008 * s.fog
	for index in fog_layers.size():
		var volume := fog_layers[index]
		volume.visible = s.fog > 0.05
		var material := volume.material as FogMaterial
		material.density = [0.55, 0.16, 0.07][index] * s.fog
		var eye := camera.global_position
		volume.position = Vector3(eye.x + sin(Time.get_ticks_msec() * 0.00004 + index * 2.0) * 4.0, _ground_at(eye.x, eye.z) + float(volume.get_meta("base")), eye.z)
	var lens_material := lens.material as ShaderMaterial
	var open := camera.global_position.y > -100.0
	lens.visible = s.rain > 0.15 and open and not _camera_sheltered()
	lens_material.set_shader_parameter("amount", 0.35 * s.rain * clampf(1.0 + camera.global_basis.z.y * -2.0, 0.3, 1.0))
	_flash_light.visible = director.flash > 0.01
	_flash_light.light_energy = director.flash * 1.2
	# Au soleil bas la neige reste rose pâle, pas saumon.
	var low_sun := smoothstep(0.45, 0.05, up) * smoothstep(-0.04, 0.05, up) * (1.0 - veil)
	_snow_tint = Vector3.ONE.lerp(Vector3(1.0, 1.29, 1.44) * 0.86, low_sun)
	_bolt_material.albedo_color = Color(5.0, 5.6, 8.0, smoothstep(0.1, 0.5, director.flash))
	_bolt.visible = director.flash > 0.08


## Teinte à passer au sol (`snow_sun`) pour corriger la neige au soleil bas.
func snow_tint() -> Vector3:
	return _snow_tint


func _ground_at(x: float, z: float) -> float:
	if ground_height.is_valid():
		return ground_height.call(x, z)
	return camera.global_position.y - 1.7


func _precipitation() -> void:
	var s: RefCounted = director.state
	var day := smoothstep(-0.1, 0.2, director.sun_direction().y)
	var light := lerpf(0.10, 1.0, day) * (1.0 if not director.kind in ["storm", "thunder"] else 0.7)
	rain_node.visible = s.rain > 0.01
	rain_node.multimesh.visible_instance_count = int(RAIN * s.rain)
	rain_far.visible = rain_node.visible
	rain_far.multimesh.visible_instance_count = int(RAIN_FAR * s.rain)
	(rain_far.material_override as ShaderMaterial).set_shader_parameter("light", light)
	drift_node.visible = s.wind_speed > 6.0 and (s.snow_depth > 0.01 or s.rain > 0.2)
	debris_node.visible = s.wind_speed > 10.0 and s.snow_depth < 0.03
	debris_node.multimesh.visible_instance_count = int(debris_node.multimesh.instance_count * smoothstep(10.0, 18.0, s.wind_speed))
	(drift_node.material_override as ShaderMaterial).set_shader_parameter("light", light)
	(debris_node.material_override as ShaderMaterial).set_shader_parameter("light", light)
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
	if camera == null:
		return
	var eye := camera.global_position
	var flat := Vector3(at.x - eye.x, 0.0, at.z - eye.z).normalized()
	var far := clampf(distance, 60.0, 400.0)
	var base := eye + flat * far
	base.y = _ground_at(base.x, base.z) if ground_height.is_valid() else 0.0
	var side := flat.cross(Vector3.UP).normalized()
	var top := base + Vector3(0, far * 0.85, 0) + side * _rng.randf_range(-0.12, 0.12) * far
	sky_material.set_shader_parameter("flash_dir", (base.lerp(top, 0.8) - eye).normalized())
	_flash_light.look_at_from_position(Vector3.ZERO, -(flat + Vector3(0, 0.6, 0)).normalized())
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := far * 0.0019
	var trunk := _jagged(top, base, side, far * 0.07, 6)
	var count := trunk.size() - 1
	for i in count:
		var t := float(i) / count
		# Le sommet se perd dans le nuage ; le canal s'affine vers le sol.
		var color := Color(1, 1, 1, smoothstep(0.0, 0.22, t))
		_ribbon(tool, trunk[i], trunk[i + 1], side * width * lerpf(1.0, 0.3, t), color)
		if i > 4 and i < count - 10 and i % 9 == 4:
			var way := side * (1.0 if _rng.randf() > 0.5 else -1.0)
			var end: Vector3 = trunk[i] + (way * _rng.randf_range(0.05, 0.16) - Vector3(0, _rng.randf_range(0.06, 0.2), 0)) * far
			var branch := _jagged(trunk[i], end, side, far * 0.025, 4)
			for k in branch.size() - 1:
				var left := 1.0 - float(k) / branch.size()
				_ribbon(tool, branch[k], branch[k + 1], side * width * 0.3 * left, Color(1, 1, 1, 0.3 * left + 0.05))
	_bolt.mesh = tool.commit()


## Déplacement des milieux : un trait brisé à toutes les échelles.
func _jagged(from: Vector3, to: Vector3, side: Vector3, sway: float, levels: int) -> Array[Vector3]:
	var points: Array[Vector3] = [from, to]
	for level in levels:
		var next: Array[Vector3] = [points[0]]
		for i in points.size() - 1:
			var middle := points[i].lerp(points[i + 1], _rng.randf_range(0.4, 0.6))
			next.append(middle + side * _rng.randf_range(-sway, sway) + Vector3(0, _rng.randf_range(-sway, sway) * 0.35, 0))
			next.append(points[i + 1])
		points = next
		sway *= 0.52
	return points


func _ribbon(tool: SurfaceTool, a: Vector3, b: Vector3, half: Vector3, color: Color) -> void:
	tool.set_color(color)
	for point: Vector3 in [a - half, a + half, b + half, a - half, b + half, b - half]:
		tool.add_vertex(point)


# --- Événements rares ------------------------------------------------------------------------------
func _on_rare(id: StringName, data: Dictionary) -> void:
	if camera == null:
		return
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
	clear_crater()
	_impact_age = 0.0
	# Bulle d'air comprimé, mur de poussière au sol, panache, puis la colonne qui reste : un lieu à découvrir.
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 64
	sphere.rings = 32
	_shock = MeshInstance3D.new()
	_shock.mesh = sphere
	var air := ShaderMaterial.new()
	air.shader = load("res://weather/shaders/shock.gdshader")
	air.render_priority = -1  # avant la poussière, qu'elle recopierait sinon par-dessus
	_shock.material_override = air
	_shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shock.position = _meteor_to
	add_child(_shock)
	_blast = _puffs(1, 220)
	_plume = _puffs(2, 90)
	_smoke_column = _puffs(0, 70)
	_embers()
	# Boule de feu : une seconde et demie de lumière chaude.
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.55, 0.22)
	fire.omni_range = 40.0
	fire.omni_attenuation = 0.9
	fire.light_energy = 12.0
	fire.position = _meteor_to + Vector3(0, 2.0, 0)
	add_child(fire)
	_debris.append(fire)
	create_tween().tween_property(fire, "light_energy", 0.0, 1.8).set_ease(Tween.EASE_IN)
	_ejecta(2.2)
	crater_formed.emit(_meteor_to, 2.2)
	meteor_impact.emit(_meteor_to)


func _puffs(kind: int, count: int) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var node := _field(count, quad, "puff.gdshader", {"kind": kind, "count": float(count), "origin": _meteor_to})
	node.visible = true
	return node


func _embers() -> void:
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 55.0
	process.initial_velocity_min = 4.0
	process.initial_velocity_max = 11.0
	process.gravity = Vector3(0.0, -9.8, 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.025
	var material := _glow(Color(3.0, 1.1, 0.25))
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = material
	var particles := GPUParticles3D.new()
	particles.amount = 90
	particles.lifetime = 1.6
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.process_material = process
	particles.draw_pass_1 = quad
	particles.position = _meteor_to
	particles.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 30, 40))
	add_child(particles)
	_debris.append(particles)


## Blocs rejetés, de plus en plus petits en s'éloignant, jusqu'à quatre rayons.
func _ejecta(radius: float) -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	var grain := NoiseTexture2D.new()
	grain.noise = noise
	grain.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.5, 0.45))
	ramp.set_color(1, Color(1.0, 0.96, 0.9))
	grain.color_ramp = ramp
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.3, 0.23, 0.17)
	stone.albedo_texture = grain
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE * 3.0
	stone.roughness = 0.95
	var shapes: Array[ArrayMesh] = []
	for i in 6:
		shapes.append(_clod())
	for i in 70:
		var angle := _rng.randf() * TAU
		var reach := radius * lerpf(1.15, 4.0, pow(_rng.randf(), 1.6))
		var size := lerpf(0.2, 0.03, (reach / radius - 1.15) / 2.85) * _rng.randf_range(0.4, 1.3)
		var block := MeshInstance3D.new()
		block.mesh = shapes[i % shapes.size()]
		block.material_override = stone
		var x := _meteor_to.x + cos(angle) * reach
		var z := _meteor_to.z + sin(angle) * reach
		var y := _ground_at(x, z) if ground_height.is_valid() else _meteor_to.y
		# Sur le bourrelet du cratère, le sol est relevé.
		y += 0.3 * exp(-pow(reach / radius - 1.05, 2.0) * 22.0)
		block.position = Vector3(x, y, z)
		block.rotation = Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4))
		block.scale = Vector3(1.0, _rng.randf_range(0.4, 0.7), _rng.randf_range(0.6, 1.3)) * size
		add_child(block)
		_debris.append(block)


## Motte cassée : une sphère grossière, sommets poussés au hasard, facettes franches.
func _clod() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 9
	sphere.rings = 5
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pushed := {}
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		var key := Vector3i((verts[index] * 100.0).round())
		if not pushed.has(key):
			pushed[key] = verts[index] * _rng.randf_range(0.55, 1.35)
		tool.add_vertex(pushed[key])
	tool.generate_normals()
	return tool.commit()


func _aftermath(delta: float) -> void:
	if _impact_age < 0.0:
		return
	_impact_age += delta
	var toward: Vector3 = director.sun_direction()
	var day := smoothstep(-0.1, 0.2, toward.y)
	for node: MultiMeshInstance3D in [_blast, _plume, _smoke_column]:
		var material := node.material_override as ShaderMaterial
		material.set_shader_parameter("age", _impact_age)
		material.set_shader_parameter("sun_dir", toward)
		material.set_shader_parameter("light", lerpf(0.25, 1.0, day))
	if _shock == null:
		return
	var radius := 1.0 + _impact_age * 34.0
	_shock.scale = Vector3.ONE * radius
	(_shock.material_override as ShaderMaterial).set_shader_parameter("strength", maxf(1.0 - _impact_age / 0.9, 0.0))
	if radius >= camera.global_position.distance_to(_meteor_to) and shake <= 0.0 and _impact_age < 0.6:
		shake = 1.0
	if _impact_age > 0.9:
		_shock.queue_free()
		_shock = null


func clear_crater() -> void:
	for node in _debris:
		node.queue_free()
	_debris.clear()
	for node: Node in [_shock, _blast, _plume, _smoke_column]:
		if node != null:
			node.queue_free()
	_shock = null
	_blast = null
	_plume = null
	_smoke_column = null
	_impact_age = -1.0
	crater_formed.emit(Vector3.ZERO, 0.0)
