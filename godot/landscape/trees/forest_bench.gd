extends Node3D
## Bench of the dense wood, outside the game: a computed ground (wavy flat, then a 30 degree slope
## from 350 to 900 m ahead), the game's sky, light, haze and grade at mid afternoon, clear weather.
##   godot --path godot --resolution 1920x1080 res://landscape/trees/forest_bench.tscn -- <args>
##   --biome=taiga|temperate|maquis --quality=2|3 --seed=6200 --near=nodes|multi
##   --shots=<dir>   5 m from a trunk, the edge from 50 m, the slope from 500 m (--views=none skips)
##   --clumps --shots=<dir>   maquis: the same slope with single shrubs, then with clumps
##   --seeds=a,b --shots=<dir>   the same view with two seeds, side by side
##   --walk --shots=<dir>   20 m walk at 6.6 m/s towards the edge, then the relay luminance check
##   --cost [--case=all|forest|parts|km2]   GPU time with and without, alternated in one process
##   --relay=from,to   band of the relay (m), 70,94 by default
## Last line: FOREST: PASS or FOREST: FAIL <why>.

const Forest := preload("forest.gd")
const Proof := preload("res://landscape/landscape_proof.gd")
const GpuBake := preload("res://landscape/gpu_bake.gd")
const Place := preload("res://landscape/place.gd")
const WeatherHook := preload("res://landscape/weather_hook.gd")
const SkyBake := preload("res://landscape/sky_bake.gd")
const Grade := preload("res://landscape/grade.gd")
const Optics := preload("res://landscape/optics.gd")
const GroundShader := preload("bench_ground.gdshader")

## Mid afternoon: sun height and azimuth (same convention as landscape_proof).
const SUN_HEIGHT := 36.0
const SUN_TURN := 56.0
## The game's daylight exposure and white balance (shore/day_light.gd).
const DAY_EXPOSURE := 1.22
const DAY_BALANCE := 0.45
const FOV := 60.0
const CYCLES := 6
const WARM := 24
const MEASURED := 24

var _args := {}
var _camera: Camera3D
var _sun: DirectionalLight3D
var _dome: ShaderMaterial
var _sky_bake: SkyBake
var _environment: Environment
var _grade: Grade
var _ground_skin: ShaderMaterial
var _forest: Forest
var _eye := Vector3.ZERO
var _quality := 2
var _biome := "taiga"
var _rise := FastNoiseLite.new()
var _km2 := false
var _verdict := PackedStringArray()
var _vram_bare := 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var cut := argument.trim_prefix("--").split("=")
		_args[cut[0]] = cut[1] if cut.size() > 1 else ""
	_biome = _args.get("biome", "taiga")
	_quality = int(_args.get("quality", "2"))
	_km2 = _args.get("case", "") == "km2"
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	Place.choose(Place.FALLBACK)
	WeatherHook.ensure()
	_rise.seed = 5
	_rise.frequency = 1.0 / 110.0
	_scene()
	await _wait(10)
	_vram_bare = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	if _args.has("seeds"):
		await _two_seeds(str(_args.seeds).split(","))
	else:
		await _plant(int(_args.get("seed", "6200")))
		if _args.has("cost"):
			await _cost()
		else:
			if _args.has("shots") and _args.get("views", "") != "none":
				await _shots()
			if _args.has("clumps"):
				await _clump_check()
			if _args.has("walk"):
				await _walk()
	print("FOREST: %s" % ("PASS" if _verdict.is_empty() else "FAIL " + "; ".join(_verdict)))
	get_tree().quit()


func _plant(seed_value: int) -> void:
	_forest = Forest.new()
	_forest.setup(_biome, height, open, seed_value)
	_forest.use_multimesh = _args.get("near", "nodes") == "multi"
	add_child(_forest)
	if _args.has("relay"):
		var band: PackedStringArray = str(_args.relay).split(",")
		_forest.relay = Vector2(float(band[0]), float(band[1]))
		_forest.shade_reach = _forest.relay.y
	if _km2:
		_forest.clip = Rect2(-500, -500, 1000, 1000)
	await _forest.build()
	_forest.stock.tell_shade_map(Proof.PROFILES[_quality].shadow, _sun.directional_shadow_mode)
	var far := _forest.far_material()
	for key: String in ["gain", "shade_floor"]:
		if _args.has(key):
			far.set_shader_parameter(key, float(_args[key]))
	if _args.has("through"):
		var t := float(_args.through)
		far.set_shader_parameter("through", Vector3(t, t * 0.93, t * 0.36))
	_ground_skin.set_shader_parameter("canopy", _forest.canopy)
	_ground_skin.set_shader_parameter("span", _forest.canopy_span)
	_ground_skin.set_shader_parameter("far_shade", _forest.relay)
	var s: Dictionary = _forest.stats
	print("FOREST: biome %s seed %d: %d trees, %d shrubs sown; in the closed wood %.0f trees/ha, %.0f shrubs/ha" % [_biome, seed_value, s.trees, s.shrubs, s.trees_per_ha, s.shrubs_per_ha])
	print("FOREST: build ms meshes %d, sow %d, photographs %d, silhouettes %d (%d nodes)" % [s.meshes_ms, s.sow_ms, s.shots_ms, s.far_ms, s.far_nodes])
	print("FOREST: triangles rank0|rank1 %s" % ", ".join(_forest.rows_table()))
	print("FOREST: sowing print %x" % s.print)
	if _biome == "maquis":
		var cover := _forest.coverage()
		print("FOREST: ground under leaves %.0f %% in the thickets, %.0f %% over the whole wood; paths and glades %.0f %%" % [cover.x * 100.0, cover.y * 100.0, cover.z * 100.0])
		if cover.x < 0.70:
			_verdict.append("thickets too open")
	var floor_: Vector2 = Forest.DENSITY[_biome]
	# Few stems in an open biome make the sample noisy: 4 % of slack on the measure.
	if s.trees_per_ha < floor_.x * 0.96 or s.shrubs_per_ha < floor_.y * 0.96:
		_verdict.append("density under the floor")


# --- Ground --------------------------------------------------------------------------------------

static func _ramp(d: float, at: float, ease_: float) -> float:
	var t := d - at + ease_ * 0.5
	if t <= 0.0:
		return 0.0
	return t * t / (2.0 * ease_) if t < ease_ else d - at


func height(x: float, z: float) -> float:
	var d := -z
	var slope := 0.577 * (_ramp(d, 360.0, 60.0) - _ramp(d, 890.0, 80.0))
	var relief := _rise.get_noise_2d(x, z) * 9.0 * smoothstep(340.0, 460.0, d)
	return 20.0 + 0.9 * sin(x * 0.043 + 1.7) * sin(z * 0.037 + 0.4) + 0.35 * sin(x * 0.11) * sin(z * 0.13) + slope + relief


## A meadow between the wood around the camera and the wood at the foot of the slope.
func open(x: float, z: float) -> float:
	if _km2:
		return 0.0
	var d := -z - 7.0 * sin(x * 0.047) - 4.0 * sin(x * 0.131)
	return smoothstep(68.0, 73.0, d) * (1.0 - smoothstep(322.0, 334.0, d))


func _terrain() -> void:
	var span := 128.0
	for cz in range(-11, 11):
		for cx in range(-11, 11):
			var low := Vector2(cx, cz) * span
			var step := 2.0 if (low + Vector2.ONE * span * 0.5).length() < 300.0 else 8.0
			var side := int(span / step)
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var indices := PackedInt32Array()
			for j in side + 1:
				for i in side + 1:
					var x := low.x + i * step
					var z := low.y + j * step
					vertices.append(Vector3(x, height(x, z), z))
					normals.append(Vector3(height(x - 1.0, z) - height(x + 1.0, z), 2.0, height(x, z - 1.0) - height(x, z + 1.0)).normalized())
			for j in side:
				for i in side:
					var a := j * (side + 1) + i
					indices.append_array([a, a + 1, a + side + 1, a + 1, a + side + 2, a + side + 1])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = _ground_skin
			add_child(node)


# --- Light and air (copied from landscape_proof._light) ------------------------------------------

func _scene() -> void:
	var bake := GpuBake.new()
	var matters := bake.texture_arrays(0, 9, 1024, "mat", [0, 2, 3, 4, 5, 7])
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(-SUN_HEIGHT), PI + deg_to_rad(SUN_TURN), 0.0)
	var toward := Basis.from_euler(_sun.rotation).z
	var clouds := bake.clouds(1536, toward)
	bake.dispose()
	var light := Color(1.0, 0.70, 0.38)
	var grey := light.get_luminance()
	_sun.light_color = light.lerp(Color(grey, grey, grey), DAY_BALANCE).linear_to_srgb()
	_sun.light_energy = 4.4
	_sun.light_angular_distance = 0.53
	_sun.light_volumetric_fog_energy = 0.8
	_sun.shadow_enabled = true
	_sun.directional_shadow_split_2 = 0.12
	_sun.directional_shadow_split_3 = 0.36
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.0
	_sun.shadow_blur = 0.8
	add_child(_sun)
	_dome = ShaderMaterial.new()
	_dome.shader = load("res://landscape/shaders/sky.gdshader")
	_dome.set_shader_parameter("sun_dir", toward)
	_dome.set_shader_parameter("dome", clouds)
	_sky_bake = SkyBake.new()
	_sky_bake.bind(_dome)
	_sky_bake.follow(toward)
	var sky := Sky.new()
	sky.sky_material = _dome
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var air := Environment.new()
	_environment = air
	air.background_mode = Environment.BG_SKY
	air.sky = sky
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.tonemap_exposure = DAY_EXPOSURE
	air.sdfgi_cascades = 4
	air.sdfgi_min_cell_size = 0.25
	air.sdfgi_use_occlusion = true
	air.sdfgi_bounce_feedback = 0.4
	air.ssao_radius = 0.6
	air.ssao_intensity = 2.2
	air.ssao_power = 1.6
	air.ssao_detail = 0.8
	air.ssao_light_affect = 0.18
	air.ssil_radius = 3.0
	air.glow_intensity = Proof.GLOW
	for level in Proof.GLOW_LEVELS.size():
		air.set_glow_level(level, Proof.GLOW_LEVELS[level])
	air.glow_normalized = true
	air.glow_bloom = 0.0
	air.glow_hdr_threshold = 3.0
	air.glow_hdr_luminance_cap = 60.0
	air.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	air.fog_enabled = true
	air.fog_light_color = Place.BASE.fog
	air.fog_light_energy = 0.55
	air.fog_density = Proof.AIR_DENSITY
	air.fog_aerial_perspective = 0.82
	air.fog_sun_scatter = 0.04
	air.fog_sky_affect = 0.0
	air.volumetric_fog_density = Place.BASE.mist
	air.volumetric_fog_albedo = Color(0.95, 0.95, 0.97)
	air.volumetric_fog_anisotropy = 0.6
	air.volumetric_fog_length = 140.0
	air.volumetric_fog_detail_spread = 2.2
	air.volumetric_fog_ambient_inject = 0.12
	air.volumetric_fog_sky_affect = 0.0
	air.adjustment_enabled = true
	air.adjustment_contrast = Place.BASE.contrast
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.far = 5000.0
	add_child(_camera)
	_camera.make_current()
	var optics := Optics.new()
	var chain := Compositor.new()
	chain.compositor_effects = [optics]
	world.compositor = chain
	_grade = Grade.new()
	add_child(_grade)
	_grade.setup(_sun, _dome, air, _camera, optics)
	_apply_quality()
	_ground_skin = ShaderMaterial.new()
	_ground_skin.shader = GroundShader
	_ground_skin.set_shader_parameter("layers", matters[0])
	_ground_skin.set_shader_parameter("details", matters[1])
	_ground_skin.set_shader_parameter("dry", 1.0 if _biome == "maquis" else 0.0)
	_terrain()


func _apply_quality() -> void:
	var profile: Dictionary = Proof.PROFILES[_quality]
	var viewport := get_viewport()
	VideoSettings.apply(viewport)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.gi_set_use_half_resolution(_quality < 3)
	RenderingServer.directional_shadow_atlas_set_size(profile.shadow, true)
	_sun.directional_shadow_max_distance = profile.reach
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_split_1 = 0.035
	_environment.sdfgi_enabled = profile.sdfgi
	_environment.ssil_enabled = profile.ssil
	_environment.ssao_enabled = profile.ssao
	_environment.volumetric_fog_enabled = profile.fog
	_environment.glow_enabled = profile.glow
	for key: String in ["tint", "vignette", "fringe", "flare"]:
		_grade.set(key, profile[key])
	# Still frames and pixel comparisons: no motion blur, no grain.
	_grade.motion_blur = false
	_grade.grain = false
	_grade.refresh()
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_8 if _quality < 3 else RenderingServer.ENV_SDFGI_RAY_COUNT_16)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES)
	print("FOREST: quality %s, 1920x1080, 3D scale %.2f" % [profile.name, viewport.scaling_3d_scale])


# --- Camera --------------------------------------------------------------------------------------

func _spot(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, height(x, z) + up, z)


func _look(eye: Vector3, at: Vector3, whole := true) -> void:
	_eye = eye
	_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at)
	_ground_skin.set_shader_parameter("forest_eye", eye)
	if _forest != null:
		_forest.update(eye, whole)


func _process(_delta: float) -> void:
	if _forest != null and _eye != Vector3.ZERO and _forest.far_material() != null:
		_forest.update(_eye)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(image: Image, title: String) -> void:
	var folder := str(_args.get("shots", "user://forest"))
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("%s-%s-%s.png" % [_biome, title, Proof.PROFILES[_quality].name])
	image.save_png(path)
	print("FOREST: image %s" % path)


## Maquis at 5 m: standing on a path, a grown tree over the thicket 6 to 9 m away.
func _path_view() -> Array:
	var best := -1e9
	var out: Array = []
	for z in range(-10, 90, 2):
		for x in range(-50, 50, 2):
			var inside := _forest.room(x, z)
			if inside > -0.9:
				continue
			var tree := _forest.tree_near(Vector2(x, z), "holm_oak")
			if tree.is_empty():
				continue
			var away := Vector2(tree.at.x - x, tree.at.z - z)
			# The path must run on in front of the eye, a little to the side of the tree.
			var clear := 0.0
			for turn: float in [-0.45, 0.45]:
				var way := away.normalized().rotated(turn)
				var run := 0.0
				for step in range(1, 13):
					run += 1.0 if _forest.room(x + way.x * step, z + way.y * step) < -0.3 else 0.0
				if run > clear:
					clear = run
			var mark := clear - absf(away.length() - 7.5) * 1.5
			if mark > best:
				best = mark
				out = [_spot(x, z, 1.7), tree.at + Vector3.UP * 1.9]
	return out


func _views() -> Dictionary:
	var tree := _forest.tree_near(Vector2(5.0, 40.0), {"taiga": "scots", "temperate": "oak", "maquis": "aleppo"}[_biome])
	var trunk: Vector3 = tree.at
	var foot := trunk + Vector3(0.45, 0.0, 1.0).normalized() * 5.0
	return {
		"5m": _path_view() if _biome == "maquis" else [_spot(foot.x, foot.z, 1.7), trunk + Vector3.UP * 2.3],
		"50m": [_spot(0.0, -122.0, 2.2), _spot(0.0, -70.0, 9.0)],
		"500m": [_spot(0.0, -100.0, 3.0), _spot(0.0, -600.0, -15.0)],
	}


func _shots() -> void:
	var views := _views()
	for title: String in str(_args.get("views", "5m,50m,500m")).split(","):
		_look(views[title][0], views[title][1])
		await _wait(90)
		_save(await _grab(), title)
		if _biome == "maquis" and title == "500m":
			await _soil_in_sight()


## Share of the far slope where the ground itself is seen between the plants.
func _soil_in_sight() -> void:
	_ground_skin.set_shader_parameter("mark", true)
	var seen: Array[int] = []
	for bare: bool in [true, false]:
		_forest.show_parts(not bare, not bare, not bare)
		await _wait(60)
		var image := await _grab()
		# Rows of the slope only: from its foot to its ridge, seen from the eye.
		var top := int(_camera.unproject_position(_spot(0.0, -880.0, 0.0)).y)
		var bottom := int(_camera.unproject_position(_spot(0.0, -375.0, 0.0)).y)
		var count := 0
		for y in range(top, bottom):
			for x in range(0, image.get_width(), 2):
				var c := image.get_pixel(x, y)
				count += 1 if minf(c.r, c.b) - c.g > 0.12 else 0
		seen.append(count)
		_save(image, "soil-bare" if bare else "soil")
	_ground_skin.set_shader_parameter("mark", false)
	_forest.show_parts(true, true, true)
	var share := float(seen[1]) / maxi(seen[0], 1)
	print("FOREST: soil in sight on the far slope %.0f %%" % (share * 100.0))
	if share > 0.25:
		_verdict.append("bare far slope")


## The foot of the slope, 275 to 320 m away, shown with single shrubs then with clumps.
func _clump_check() -> void:
	var was := _forest.clump_band
	_look(_spot(0.0, -100.0, 3.0), _spot(0.0, -430.0, 0.0))
	var top := int(_camera.unproject_position(_spot(0.0, -420.0, 0.0)).y)
	var bottom := int(_camera.unproject_position(_spot(0.0, -375.0, 0.0)).y)
	var luma: Array[float] = []
	for band: Vector2 in [Vector2(90000.0, 90001.0), Vector2(200.0, 201.0)]:
		_forest.clump_band = band
		_forest.rebuild()
		_look(_eye, _spot(0.0, -430.0, 0.0))
		await _wait(60)
		var image := await _grab()
		_save(image, "slope-singles" if luma.is_empty() else "slope-clumps")
		var sum := 0.0
		for y in range(top, bottom):
			for x in range(560, 1360, 2):
				sum += image.get_pixel(x, y).get_luminance()
		luma.append(sum / maxf((bottom - top) * 400.0, 1.0))
	_forest.clump_band = was
	_forest.rebuild()
	print("FOREST: slope at 275-320 m, mean luminance singles %.4f, clumps %.4f, gap %+.1f %%" % [luma[0], luma[1], (luma[1] / luma[0] - 1.0) * 100.0])


func _two_seeds(seeds: PackedStringArray) -> void:
	var both := Image.create_empty(3840, 1080, false, Image.FORMAT_RGB8)
	for n in 2:
		await _plant(int(seeds[n]))
		_look(_spot(0.0, -150.0, 45.0), _spot(0.0, -20.0, 4.0))
		await _wait(90)
		var image := await _grab()
		image.convert(Image.FORMAT_RGB8)
		both.blit_rect(image, Rect2i(0, 0, 1920, 1080), Vector2i(1920 * n, 0))
		_eye = Vector3.ZERO
		_forest.queue_free()
		_forest = null
		await _wait(5)
	both.fill_rect(Rect2i(1918, 0, 4, 1080), Color.WHITE)
	_save(both, "seeds-%s-%s" % [seeds[0], seeds[1]])


# --- Relay ---------------------------------------------------------------------------------------

func _walk() -> void:
	var from := -168.0
	_look(_spot(0.0, from, 2.0), _spot(0.0, -70.0, 9.0))
	await _wait(90)
	var sheet := Image.create_empty(640 * 3, 360 * 4, false, Image.FORMAT_RGB8)
	var travelled := 0.0
	var frame := 0
	var shot := 0
	while shot < 13:
		_look(_spot(0.0, from + travelled, 2.0), _spot(0.0, -70.0, 9.0), false)
		if frame % 15 == 0:
			var image := await _grab()
			image.convert(Image.FORMAT_RGB8)
			_save(image, "walk-%02d" % shot)
			if shot < 12:
				sheet.blit_rect(image, Rect2i(640, 300, 640, 360), Vector2i(shot % 3, shot / 3) * Vector2i(640, 360))
			shot += 1
		await get_tree().process_frame
		frame += 1
		travelled += 6.6 / 60.0
	_save(sheet, "walk-sheet")
	print("FOREST: near update while walking: worst %.2f ms (budget %.1f)" % [_forest.worst_update_usec / 1000.0, _forest.budget_usec / 1000.0])
	await _relay_check()


## The same trees of the edge, 80 to 100 m away, as real rank 1 meshes then as silhouettes.
func _relay_check() -> void:
	var eye := _spot(0.0, -154.0, 2.2)
	var was := [_forest.near_switch, _forest.relay, _forest.shade_reach]
	_look(eye, _spot(0.0, -70.0, 9.0))
	_eye = Vector3.ZERO
	var count := _forest.isolate(eye, 80.0, 100.0, false)
	_forest.show_parts(false, false, false)
	await _wait(60)
	var bare := await _grab()
	_forest.show_parts(true, true, true)
	await _wait(60)
	var meshes := await _grab()
	_save(meshes, "relay-meshes")
	_forest.isolate(eye, 80.0, 100.0, true)
	await _wait(60)
	var cards := await _grab()
	_save(cards, "relay-cards")
	_forest.restore(was[0], was[1], was[2])
	var a := _measure(meshes, bare)
	var b := _measure(cards, bare)
	var luma: float = b.luma / a.luma - 1.0
	print("FOREST: relay check on %d trees at 80-100 m: mean luminance meshes %.4f, silhouettes %.4f, gap %+.1f %%" % [count, a.luma, b.luma, luma * 100.0])
	print("FOREST: relay covered pixels meshes %d, silhouettes %d (%+.1f %%); mean rgb %.3f/%.3f/%.3f vs %.3f/%.3f/%.3f" % [
		a.pixels, b.pixels, (float(b.pixels) / a.pixels - 1.0) * 100.0, a.rgb.x, a.rgb.y, a.rgb.z, b.rgb.x, b.rgb.y, b.rgb.z])
	if absf(luma) > 0.05:
		_verdict.append("relay luminance gap %.1f %%" % (luma * 100.0))


## Mean display luminance and colour of the pixels a tree changed.
func _measure(image: Image, bare: Image) -> Dictionary:
	var sum := Vector3.ZERO
	var pixels := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			var b := bare.get_pixel(x, y)
			if absf(c.r - b.r) + absf(c.g - b.g) + absf(c.b - b.b) > 0.09:
				sum += Vector3(c.r, c.g, c.b)
				pixels += 1
	var mean := sum / maxi(pixels, 1)
	return {"pixels": pixels, "rgb": mean, "luma": mean.dot(Vector3(0.2126, 0.7152, 0.0722))}


# --- Cost ----------------------------------------------------------------------------------------

func _cost() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var wood := [_spot(0.0, 45.0, 1.8), _spot(0.0, -60.0, 6.0)]
	var slope := [_spot(0.0, -100.0, 3.0), _spot(0.0, -600.0, -15.0)]
	var all := func() -> void: _forest.show_parts(true, true, true)
	var none := func() -> void: _forest.show_parts(false, false, false)
	if _km2:
		var middle := [_spot(0.0, 0.0, 1.8), _spot(0.0, -100.0, 6.0)]
		var inside := 0
		for p in _forest.obstacles(Vector2.ZERO, 710.0):
			inside += 1 if _forest.clip.has_point(Vector2(p.x, p.y)) else 0
		print("FOREST: km2 case, %d stems (trees and shrubs) sown inside the square kilometre" % inside)
		await _compare("km2 (all vs none)", middle, all, none)
		_report_memory()
		return
	var which: String = _args.get("case", "all")
	if which in ["all", "forest"]:
		await _compare("a. whole forest, in the wood (all vs none)", wood, all, none)
		await _compare("a2. whole forest, facing the slope (all vs none)", slope, all, none)
		await _compare("d. tree shadows, in the wood (with vs without)", wood, all, func() -> void: _forest.show_parts(true, true, false))
	if which in ["all", "parts"]:
		await _compare("c. silhouettes only, in the wood", wood, func() -> void: _forest.show_parts(false, true, false), none)
		await _compare("c2. silhouettes only, facing the slope", slope, func() -> void: _forest.show_parts(false, true, false), none)
		_forest.clip = Rect2(-50, -55, 100, 100)
		_forest.rebuild()
		await _compare("b. one near hectare only", wood, all, none)
		_forest.clip = Rect2()
		_forest.rebuild()
	print("FOREST: relay %.0f-%.0f m, near %s, %d live near nodes" % [_forest.relay.x, _forest.relay.y, "multimesh" if _forest.use_multimesh else "nodes", _forest.live_nodes()])
	_report_memory()


func _report_memory() -> void:
	var total := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	print("FOREST: video memory %d MB, of which the forest adds %d MB (ground, sky and targets alone %d MB)" % [total >> 20, (total - _vram_bare) >> 20, _vram_bare >> 20])


static func _quartiles(values: PackedFloat32Array) -> Vector3:
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	return Vector3(sorted[n / 4], sorted[n / 2], sorted[n * 3 / 4])


## GPU time of two states of the same view, alternated so that a drifting machine cancels out.
func _compare(title: String, view: Array, with: Callable, without: Callable) -> void:
	_look(view[0], view[1])
	with.call()
	await _wait(60)
	var rid := get_viewport().get_viewport_rid()
	var times := [PackedFloat32Array(), PackedFloat32Array()]
	var tris := [0, 0]
	var draws := [0, 0]
	var deltas := PackedFloat32Array()
	for cycle in CYCLES:
		var medians := [0.0, 0.0]
		for turn in 2:
			var state := turn if cycle % 2 == 0 else 1 - turn
			(with if state == 0 else without).call()
			await _wait(WARM)
			var block := PackedFloat32Array()
			for i in MEASURED:
				await get_tree().process_frame
				block.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			times[state].append_array(block)
			medians[state] = _quartiles(block).y
			tris[state] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			draws[state] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		deltas.append(medians[0] - medians[1])
	_forest.show_parts(true, true, true)
	var a := _quartiles(times[0])
	var b := _quartiles(times[1])
	var d := _quartiles(deltas)
	var spread := maxf((a.z - a.x) / a.y, (b.z - b.x) / b.y) * 100.0
	print("COST %s | %s | with %.2f ms (iqr %.2f) without %.2f ms (iqr %.2f) | delta %.2f ms (cycle quartiles %.2f..%.2f) | tris %.2f M vs %.2f M | draws %d vs %d | %d frames each%s" % [
		Proof.PROFILES[_quality].name, title, a.y, a.z - a.x, b.y, b.z - b.x, d.y, d.x, d.z,
		tris[0] / 1e6, tris[1] / 1e6, draws[0], draws[1], times[0].size(), " | POLLUTED" if spread > 10.0 else ""])
