extends Node3D
## Preuve de rendu : un méandre en fin de journée, quelques millénaires après nous.
## Arguments après `--` : `--quality=0..3`, `--shots=dossier` (trois captures puis sortie).
## Touches : 1 à 4 pour la qualité, Échap pour libérer la souris.

const GpuBake := preload("gpu_bake.gd")
const Ground := preload("ground.gd")
const Cover := preload("cover.gd")
const Remains := preload("remains.gd")
const Walker := preload("walker.gd")

const SUN_HEIGHT := 14.0
const SUN_TURN := 56.0

const PROFILES := [
	{"name": "bas", "scale": 0.5, "sdfgi": false, "ssil": false, "ssao": false, "fog": false, "shadow": 2048, "reach": 110.0, "density": 0.40, "spread": 0.65, "blades": false, "rays": 0, "dof": false},
	{"name": "moyen", "scale": 0.59, "sdfgi": false, "ssil": false, "ssao": true, "fog": true, "shadow": 2048, "reach": 150.0, "density": 0.65, "spread": 0.8, "blades": false, "rays": 14, "dof": false},
	{"name": "eleve", "scale": 0.67, "sdfgi": true, "ssil": false, "ssao": true, "fog": true, "shadow": 4096, "reach": 190.0, "density": 0.85, "spread": 1.0, "blades": true, "rays": 22, "dof": true},
	{"name": "ultra", "scale": 1.0, "sdfgi": true, "ssil": true, "ssao": true, "fog": true, "shadow": 8192, "reach": 240.0, "density": 1.0, "spread": 1.25, "blades": true, "rays": 32, "dof": true},
]

var _ground: Node3D
var _cover: Node3D
var _remains: Node3D
var _walker: Node3D
var _water: ShaderMaterial
var _environment: Environment
var _sun: DirectionalLight3D
var _lens: CameraAttributesPractical
var _shots := ""
var _views: Array = []
var _wait := 0


func _ready() -> void:
	var quality := 2
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--quality="):
			quality = clampi(int(argument.trim_prefix("--quality=")), 0, 3)
		elif argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
	var started := Time.get_ticks_msec()
	var bake := GpuBake.new()
	if not bake.is_ready():
		print("LANDSCAPE: no compute device (headless?), nothing to draw")
		return
	var solids: Array = bake.texture_arrays(0, 9, 1024)
	var plants: Array = bake.texture_arrays(16, 6, 512)
	print("LANDSCAPE: textures %d ms" % (Time.get_ticks_msec() - started))
	_ground = Ground.new()
	add_child(_ground)
	_ground.build(bake, solids[0], solids[1])
	print("LANDSCAPE: ground %d ms" % (Time.get_ticks_msec() - started))
	_remains = Remains.new()
	add_child(_remains)
	_remains.setup(_ground, solids[0], solids[1])
	_remains.build(bake, plants[0], plants[1])
	print("LANDSCAPE: solids %d ms" % (Time.get_ticks_msec() - started))
	bake.dispose()
	_cover = Cover.new()
	add_child(_cover)
	_cover.build(_ground, plants[0], plants[1], _remains.material(7, 0.8, 0.45, 0.0, 0.0, 0.25, 0.8))
	var skin := ShaderMaterial.new()
	skin.shader = preload("shaders/creature.gdshader")
	skin.set_shader_parameter("layers", solids[0])
	skin.set_shader_parameter("layer_detail", solids[1])
	_walker = Walker.new()
	add_child(_walker)
	_walker.setup(_ground, _remains.blockers, skin)
	_light()
	_add_water(solids[0], solids[1])
	var start: float = _ground.river_x(1.0) + _ground.river_half(1.0) + 2.4
	_walker.place(start, 1.0, 0.12)
	set_quality(quality)
	print("LANDSCAPE: ready %d ms, quality %s" % [Time.get_ticks_msec() - started, PROFILES[quality].name])
	if not _shots.is_empty():
		_begin_shots()


func set_quality(index: int) -> void:
	var profile: Dictionary = PROFILES[index]
	var view := get_viewport()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	view.scaling_3d_scale = profile.scale
	view.fsr_sharpness = 0.5
	RenderingServer.directional_shadow_atlas_set_size(profile.shadow, true)
	_sun.directional_shadow_max_distance = profile.reach
	_environment.sdfgi_enabled = profile.sdfgi
	_environment.ssil_enabled = profile.ssil
	_environment.ssao_enabled = profile.ssao
	_environment.volumetric_fog_enabled = profile.fog
	_lens.dof_blur_far_enabled = profile.dof
	_lens.dof_blur_near_enabled = profile.dof
	_water.set_shader_parameter("reflection_steps", profile.rays)
	_cover.set_quality(profile.density, profile.spread, profile.blades)
	_ground.near_material.set_shader_parameter("grass_reach", 130.0 * profile.spread)


func _unhandled_key_input(event: InputEvent) -> void:
	if _cover != null and event.is_pressed() and not event.is_echo():
		var index: int = event.keycode - KEY_1
		if index >= 0 and index < PROFILES.size():
			set_quality(index)


func _process(_delta: float) -> void:
	if _walker == null:
		return
	var at: Vector3 = _walker.global_position
	_cover.follow(_walker.camera.global_position, Vector4(at.x, at.y, at.z, 0.30))


func _light() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(-SUN_HEIGHT), PI + deg_to_rad(SUN_TURN), 0.0)
	# Teinte et force tirées de la transmission du ciel à cette hauteur (atmosphere.gdshaderinc).
	_sun.light_color = Color(1.0, 0.70, 0.38).linear_to_srgb()
	_sun.light_energy = 4.4
	_sun.light_angular_distance = 0.53
	_sun.light_volumetric_fog_energy = 0.8
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_split_1 = 0.035
	_sun.directional_shadow_split_2 = 0.12
	_sun.directional_shadow_split_3 = 0.36
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.0
	_sun.shadow_blur = 0.8
	add_child(_sun)
	var toward := _sun.global_basis.z
	var dome := ShaderMaterial.new()
	dome.shader = preload("shaders/sky.gdshader")
	dome.set_shader_parameter("sun_dir", toward)
	var sky := Sky.new()
	sky.sky_material = dome
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.tonemap_exposure = 1.15
	_environment.sdfgi_cascades = 4
	_environment.sdfgi_min_cell_size = 0.25
	_environment.sdfgi_use_occlusion = true
	_environment.sdfgi_bounce_feedback = 0.4
	_environment.ssao_radius = 0.7
	_environment.ssao_intensity = 1.6
	_environment.ssil_radius = 3.0
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.35
	_environment.glow_bloom = 0.02
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_environment.fog_enabled = true
	_environment.fog_light_color = Color(0.62, 0.66, 0.72)
	_environment.fog_light_energy = 0.55
	_environment.fog_density = 0.00055
	_environment.fog_aerial_perspective = 0.75
	_environment.fog_sun_scatter = 0.04
	_environment.fog_sky_affect = 0.0
	_environment.volumetric_fog_density = 0.0020
	_environment.volumetric_fog_albedo = Color(0.95, 0.95, 0.97)
	_environment.volumetric_fog_anisotropy = 0.6
	_environment.volumetric_fog_length = 140.0
	_environment.volumetric_fog_detail_spread = 2.2
	_environment.volumetric_fog_ambient_inject = 0.25
	_environment.volumetric_fog_sky_affect = 0.0
	_environment.adjustment_enabled = true
	_environment.adjustment_contrast = 1.08
	_environment.adjustment_saturation = 1.08
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	# Brume basse sur l'eau.
	var mist := FogVolume.new()
	mist.size = Vector3(130.0, 2.6, 380.0)
	mist.position = Vector3(0.0, 0.9, -40.0)
	var haze := FogMaterial.new()
	haze.density = 0.010
	haze.height_falloff = 1.1
	haze.edge_fade = 0.35
	mist.material = haze
	add_child(mist)
	_lens = CameraAttributesPractical.new()
	_lens.dof_blur_amount = 0.035
	_lens.dof_blur_far_distance = 55.0
	_lens.dof_blur_far_transition = 90.0
	_lens.dof_blur_near_distance = 0.75
	_lens.dof_blur_near_transition = 0.5
	_walker.camera.attributes = _lens


func _add_water(layers: Texture2DArray, detail: Texture2DArray) -> void:
	_water = ShaderMaterial.new()
	_water.shader = preload("shaders/water.gdshader")
	_ground.bind(_water)
	_water.set_shader_parameter("layers", layers)
	_water.set_shader_parameter("layer_detail", detail)
	_water.set_shader_parameter("sun_dir", _sun.global_basis.z)
	var plane := PlaneMesh.new()
	plane.size = Vector2(Ground.FAR_SIZE, Ground.FAR_SIZE)
	plane.subdivide_depth = 32
	plane.subdivide_width = 32
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = _water
	# Même pente que `water_y` : l'eau descend vers les z négatifs.
	node.rotation.x = -atan(0.003)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _begin_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_shots)
	_walker.driven = false
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	var camera: Camera3D = _walker.camera
	var third := camera.global_transform
	var spot: Vector3 = _remains.ruin_spot
	var z := 34.0
	var high := Vector3(_ground.river_x(z) + 9.0, 0.0, z)
	high.y = _ground.height(high.x, high.z) + 5.5
	var wide := Transform3D(Basis.IDENTITY, high).looking_at(Vector3(_ground.river_x(-40.0) + 6.0, 1.5, -40.0))
	var close := Vector3(spot.x - 4.6, 0.0, spot.z + 4.4)
	close.y = maxf(_ground.height(close.x, close.z), 0.0) + 1.25
	var ruin := Transform3D(Basis.IDENTITY, close).looking_at(spot + Vector3(0.7, 0.75, -0.3))
	_views = [["troisieme-personne", third, 58.0], ["plan-large", wide, 50.0], ["vestige", ruin, 46.0]]
	_next_view()
	RenderingServer.frame_post_draw.connect(_on_drawn)


func _next_view() -> void:
	_walker.camera.global_transform = _views[0][1]
	_walker.camera.fov = _views[0][2]
	_wait = 110


func _on_drawn() -> void:
	_wait -= 1
	if _wait > 0 or _views.is_empty():
		return
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_shots, _views[0][0]]
	if image.save_png(path) != OK:
		push_error("LANDSCAPE: cannot write " + path)
	print("LANDSCAPE: saved %s %s" % [path, image.get_size()])
	_views.pop_front()
	if _views.is_empty():
		get_tree().quit()
	else:
		_next_view()
